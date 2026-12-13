"""Build reviewed SQL definitions from the saved development definitions.

Does not connect to SQL or execute a migration. Each replacement is checked.
"""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
BACKUP = ROOT / 'doc/PolizaUnica/respaldo-procedimientos'


def load(name):
    text = (BACKUP / (name + '.sql')).read_text(encoding='utf-8-sig').strip()
    text = re.sub(r'^CREATE\s+(?:OR\s+ALTER\s+)?PROCEDURE', 'CREATE OR ALTER PROCEDURE', text, count=1, flags=re.I)
    if not text.startswith('CREATE OR ALTER PROCEDURE'):
        raise ValueError(f'Invalid procedure backup: {name}')
    return text


def replace(text, old, new, count=1):
    if text.count(old) != count:
        raise ValueError(f'Expected {count} occurrences: {old[:100]}')
    return text.replace(old, new)


receipt = load('ALMA.SP_CerrarRecepcionPatrimonial')
receipt = replace(receipt, 'IF @PolizaId IS NOT NULL RETURN;', '''IF EXISTS (
     SELECT 1 FROM CONTA.PolizaEtapa E
     CROSS APPLY OPENJSON(E.DocumentosJson) WITH(Documento nvarchar(40),DocumentoId int) J
     WHERE J.Documento='OrdenCompra' AND J.DocumentoId=@OrdenId AND E.EsReversa=0)
     RETURN;
 SET @PolizaId=NULL;''')
end = receipt.rfind('END;')
receipt = receipt[:end] + '''DECLARE @ReqGeneral int;
 SELECT @ReqGeneral=FKIdRequisicion_ORCO FROM ORCO.OrdenCompra WHERE PKIdOrdenCompra=@OrdenId;
 EXEC CONTA.SP_UnificarPolizaRequisicion @ReqGeneral,@EmpresaId,@UsuarioId,@PolizaId OUTPUT;
''' + receipt[end:]

exit_sql = load('ALMA.SP_CREATE_PolizaSalidaAlmacen')
# A general header is not the receipt for a previously posted delivery.
anchor = '    DECLARE @Detalle TABLE'
exit_sql = replace(exit_sql, anchor, '''    -- Una nueva entrega registra su propio lote; nunca modifica lotes anteriores.
    DECLARE @PolizaGeneralAnterior int;
    SELECT @PolizaGeneralAnterior=FKIdPoliza_CONTA FROM ALMA.SolicitudSalida WHERE PKIdSolicitudSalida=@PKIdSolicitudSalida;

''' + anchor)
exit_sql = replace(exit_sql, '''        BEGIN TRANSACTION;
        SET @StartedTransaction = 1;''', '')
anchor = '        SET @NombrePoliza = LEFT(CONCAT'
exit_sql = replace(exit_sql, anchor, '''        BEGIN TRANSACTION;
        SET @StartedTransaction = 1;
        IF EXISTS(SELECT 1 FROM CONTA.PolizaRequisicion WITH(UPDLOCK,HOLDLOCK) WHERE FKIdPoliza_CONTA=@PolizaGeneralAnterior)
        BEGIN
            UPDATE D SET Importe=D.Importe-ISNULL((
                SELECT SUM(ISNULL(P.ImporteDebe,0)) FROM CONTA.PolizaDetalle P
                JOIN CONTA.PolizaMovimientoEtapa M ON M.FKIdPolizaDetalle_CONTA=P.PKIdPolizaDetalle
                JOIN CONTA.PolizaEtapa E ON E.PKIdPolizaEtapa=M.FKIdPolizaEtapa_CONTA
                CROSS APPLY OPENJSON(E.DocumentosJson) WITH(Documento nvarchar(40),DocumentoId int) J
                WHERE E.FKIdPoliza_CONTA=@PolizaGeneralAnterior AND J.Documento='SalidaAlmacen' AND J.DocumentoId=@PKIdSolicitudSalida
                  AND P.FKIdReferencia=D.PKIdDetalleSolicitudSalida AND P.FKIdTipoDetallePoliza_SIS=1 AND P.Activo=1 AND E.EsReversa=0
                  AND NOT EXISTS(SELECT 1 FROM CONTA.PolizaDetalle R WHERE R.FKIdDetalleOriginal_CONTA=P.PKIdPolizaDetalle AND R.Activo=1)),0)
            FROM @Detalle D;
            IF EXISTS(SELECT 1 FROM @Detalle WHERE Importe<0)
            BEGIN
                SET @Error=N'La entrega contabilizada no puede disminuir; registre su reversa.';
                GOTO Fail;
            END;
            DELETE FROM @Detalle WHERE Importe=0;
            IF NOT EXISTS(SELECT 1 FROM @Detalle)
            BEGIN
                SET @PKIdPoliza=@PolizaGeneralAnterior;
                COMMIT TRANSACTION;
                SET @StartedTransaction=0;
                SELECT ResultJson=(SELECT N'success' AS Tipo,N'La entrega ya fue contabilizada.' AS Mensaje,@PKIdPoliza AS Id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
                RETURN 0;
            END;
        END;

''' + anchor)
# After the source document has been read, its canonical header must not be edited.
anchor = '        COMMIT TRANSACTION;'
pos = exit_sql.rfind(anchor)
exit_sql = exit_sql[:pos] + '''        DECLARE @ReqGeneral int,@EmpresaGeneral int;
        SELECT @ReqGeneral=MIN(RequisicionId),@EmpresaGeneral=MIN(EmpresaId)
        FROM CONTA.Vw_PolizaOrigenRequisicion WHERE PolizaId=@PKIdPoliza;
        IF @ReqGeneral IS NOT NULL
            EXEC CONTA.SP_UnificarPolizaRequisicion @ReqGeneral,@EmpresaGeneral,@IdUser,@PKIdPoliza OUTPUT;

''' + exit_sql[pos:]
# Source checks run before accounting. The old header itself remains immutable.
anchor = '        IF @PKIdPoliza IS NOT NULL'
if exit_sql.count(anchor) != 2:
    raise ValueError('Expected existence and authorization checks for exit header')
pos = exit_sql.index(anchor)
exit_sql = exit_sql[:pos] + '''        IF EXISTS(SELECT 1 FROM CONTA.PolizaRequisicion WHERE FKIdPoliza_CONTA=@PKIdPoliza)
            SET @PKIdPoliza=NULL;

''' + exit_sql[pos:]

# Join the caller transaction without rolling it back or masking the original
# accounting error. Lock the source before reading quantities and prior posting.
exit_sql = replace(exit_sql, '    SELECT @PolizaGeneralAnterior=FKIdPoliza_CONTA FROM ALMA.SolicitudSalida WHERE PKIdSolicitudSalida=@PKIdSolicitudSalida;', '')
exit_sql = replace(exit_sql, '    BEGIN TRY\n', '''    BEGIN TRY
        IF @@TRANCOUNT=0
        BEGIN
            BEGIN TRANSACTION;
            SET @StartedTransaction=1;
        END
        ELSE SAVE TRANSACTION SalidaAlmacenPolizaSave;
''')
exit_sql = replace(exit_sql, '            @FechaSolicitud = ss.FechaSolicitud,', '''            @PolizaGeneralAnterior=ss.FKIdPoliza_CONTA,
            @FechaSolicitud = ss.FechaSolicitud,''')
exit_sql = replace(exit_sql, '        FROM ALMA.SolicitudSalida ss\n', '        FROM ALMA.SolicitudSalida ss WITH(UPDLOCK,HOLDLOCK)\n', count=2)
exit_sql = replace(exit_sql, '''        BEGIN TRANSACTION;
        SET @StartedTransaction = 1;''', '')
exit_sql = replace(exit_sql, '                COMMIT TRANSACTION;', '                IF @StartedTransaction=1 COMMIT TRANSACTION;')
exit_sql = replace(exit_sql, '        COMMIT TRANSACTION;', '        IF @StartedTransaction=1 COMMIT TRANSACTION;')
exit_sql = replace(exit_sql, '''        IF @StartedTransaction = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;''', '''        IF @StartedTransaction=1 AND XACT_STATE()<>0
            ROLLBACK TRANSACTION;
        ELSE IF @StartedTransaction=0 AND XACT_STATE()=1
            ROLLBACK TRANSACTION SalidaAlmacenPolizaSave;''', count=2)
catch_result = exit_sql.rfind('        SELECT ResultJson =')
exit_sql = exit_sql[:catch_result] + '        THROW;\n' + exit_sql[exit_sql.index('    END CATCH', catch_result):]

baja = load('ALMA.SP_CREATE_PolizaSalidaPatrimonio')
anchor = '        IF @StartedTran = 1'
if anchor not in baja:
    raise ValueError('Baja transaction anchor changed')
# Only the successful path; do not inject into the catch/rollback path.
pos = baja.index(anchor, baja.index('SET FKIdPoliza_CONTA = @PKIdPoliza'))
baja = baja[:pos] + '''        DECLARE @ReqGeneral int,@EmpresaGeneral int;
        SELECT @ReqGeneral=MIN(RequisicionId),@EmpresaGeneral=MIN(EmpresaId)
        FROM CONTA.Vw_PolizaOrigenRequisicion WHERE PolizaId=@PKIdPoliza;
        IF @ReqGeneral IS NOT NULL
            EXEC CONTA.SP_UnificarPolizaRequisicion @ReqGeneral,@EmpresaGeneral,@IdUser,@PKIdPoliza OUTPUT;

''' + baja[pos:]

reversal = load('PRES.SP_RegresarChequeASolicitudSuficiencia')
# Validate the chain before deriving the request. Otherwise a missing CLC or
# contract is reported as an inactive requisition, hiding the actual cause.
chain_start = reversal.index('        IF @PKIdContrato IS NULL OR @PKIdAutorizacion IS NULL OR @PKIdSolicitud IS NULL')
chain_end = reversal.index('        IF EXISTS\n        (\n            SELECT 1 FROM PRES.Cheque WITH', chain_start)
chain_guards = reversal[chain_start:chain_end]
reversal = reversal[:chain_start] + reversal[chain_end:]
request_lookup = reversal.index('        SELECT @PKIdRequisicion = S.FKIdRequisicion_ORCO')
reversal = reversal[:request_lookup] + chain_guards + reversal[request_lookup:]
old_condition = '''AND (C.Estatus >= 2 OR EXISTS
          (SELECT 1 FROM CONTA.Poliza P
           WHERE P.PKIdPoliza = C.FKIdPoliza_CONTA
             AND P.Activo = 1 AND P.Autorizado = 1));'''
reversal = replace(reversal, old_condition, '''AND (C.Estatus>=2 OR EXISTS(
            SELECT 1 FROM CONTA.PolizaEtapa E
            CROSS APPLY OPENJSON(E.DocumentosJson) WITH(Documento nvarchar(40),DocumentoId int) J
            WHERE E.FKIdPoliza_CONTA=C.FKIdPoliza_CONTA AND E.Autorizado=1 AND E.EsReversa=0
              AND J.Documento='Cheque' AND J.DocumentoId=C.PKIdCheque));''')
# A general ledger is intentionally shared by the documents of the same request.
start = reversal.index('        INSERT INTO @Polizas (FKIdPolizaOriginal_CONTA, Etapas)')
end = reversal.index('        INSERT INTO PRES.RegresoChequeSuficiencia', start)
reversal = reversal[:start] + '''        -- Seleccionar lotes pendientes, no la cabecera general completa.
        INSERT INTO @Polizas(FKIdPolizaOriginal_CONTA,Etapas)
        SELECT E.PolizaOrigenId,LEFT(E.Concepto,250)
        FROM CONTA.PolizaEtapa E JOIN CONTA.PolizaRequisicion P ON P.FKIdPoliza_CONTA=E.FKIdPoliza_CONTA
        WHERE P.FKIdRequisicion_ORCO=@PKIdRequisicion AND P.FKIdEmpresa_SIS=@FKIdEmpresa_SIS AND E.EsReversa=0
          AND EXISTS(SELECT 1 FROM CONTA.PolizaMovimientoEtapa M JOIN CONTA.PolizaDetalle D ON D.PKIdPolizaDetalle=M.FKIdPolizaDetalle_CONTA
              WHERE M.FKIdPolizaEtapa_CONTA=E.PKIdPolizaEtapa AND D.Activo=1 AND D.FKIdDetalleOriginal_CONTA IS NULL
                AND NOT EXISTS(SELECT 1 FROM CONTA.PolizaDetalle R WHERE R.FKIdDetalleOriginal_CONTA=D.PKIdPolizaDetalle AND R.Activo=1));
        IF NOT EXISTS(SELECT 1 FROM @Polizas) THROW 51009,'No hay movimientos originales pendientes de reversa.',1;
        IF EXISTS(SELECT 1 FROM @Polizas X JOIN CONTA.PolizaEtapa E ON E.PolizaOrigenId=X.FKIdPolizaOriginal_CONTA
            JOIN CONTA.PolizaMovimientoEtapa M ON M.FKIdPolizaEtapa_CONTA=E.PKIdPolizaEtapa
            JOIN CONTA.PolizaDetalle D ON D.PKIdPolizaDetalle=M.FKIdPolizaDetalle_CONTA
            WHERE D.Activo=1 AND NOT EXISTS(SELECT 1 FROM CONTA.PolizaDetalle R WHERE R.FKIdDetalleOriginal_CONTA=D.PKIdPolizaDetalle AND R.Activo=1)
            GROUP BY E.PKIdPolizaEtapa HAVING ABS(SUM(ISNULL(D.ImporteDebe,0)-ISNULL(D.ImporteHaber,0)))>0.005)
            THROW 51010,'Un lote pendiente de reversa no esta balanceado.',1;

''' + reversal[end:]
reversal = replace(reversal, '            @PKIdPolizaReversion INT,', '''            @PKIdPolizaReversion INT,
            @PolizaGeneralOrigen int,@EtapaOriginalId int,@EtapaAutorizada bit,''')
start = reversal.index('            SELECT @FKIdAnio = P.FKIdAnio_SIS,')
end = reversal.index('            SET @ClaveReversion = NULL;', start)
reversal = reversal[:start] + '''            SELECT @FKIdTipoPoliza=E.FKIdTipoPoliza_SIS,@ClaveOriginal=E.ClaveOrigen,
                   @PolizaGeneralOrigen=E.FKIdPoliza_CONTA,@EtapaOriginalId=E.PKIdPolizaEtapa,@EtapaAutorizada=E.Autorizado
            FROM CONTA.PolizaEtapa E WHERE E.PolizaOrigenId=@PKIdPolizaOriginal;
            SET @FechaPoliza=CONVERT(date,GETDATE());
            SET @FKIdMes=MONTH(@FechaPoliza);
            SET @FKIdAnio=NULL;
            SELECT @FKIdAnio=PKIdAnio FROM SIS.Anio WHERE Clave=YEAR(@FechaPoliza) AND Activo=1;
            IF @FKIdAnio IS NULL THROW 51012,'No existe un ejercicio activo para la fecha de la reversa.',1;

''' + reversal[end:]
reversal = replace(reversal, '''                @IdUser,
                0,
                1,
                SYSDATETIME(),
                SYSDATETIME()''', '''                @IdUser,
                0,
                @EtapaAutorizada,
                SYSDATETIME(),
                CASE WHEN @EtapaAutorizada=1 THEN SYSDATETIME() ELSE NULL END''')
reversal = replace(reversal, '''                FKIdReferencia,
                FKIdTipoDetallePoliza_SIS,''', '''                FKIdReferencia,
                FKIdDetalleOriginal_CONTA,
                FKIdTipoDetallePoliza_SIS,''')
reversal = replace(reversal, '''                   @PKIdCheque,
                   CASE D.FKIdTipoDetallePoliza_SIS''', '''                   @PKIdCheque,
                   D.PKIdPolizaDetalle,
                   CASE D.FKIdTipoDetallePoliza_SIS''')
# Compensate only still-unreversed source movements, never previous reversals.
anchor = '''            WHERE D.FKIdPoliza_CONTA = @PKIdPolizaOriginal
              AND D.Activo = 1;'''
reversal = replace(reversal, anchor, '''            WHERE EXISTS(SELECT 1 FROM CONTA.PolizaMovimientoEtapa M JOIN CONTA.PolizaEtapa E ON E.PKIdPolizaEtapa=M.FKIdPolizaEtapa_CONTA
                WHERE M.FKIdPolizaDetalle_CONTA=D.PKIdPolizaDetalle AND E.PolizaOrigenId=@PKIdPolizaOriginal) AND D.Activo=1
              AND D.FKIdDetalleOriginal_CONTA IS NULL
              AND NOT EXISTS(SELECT 1 FROM CONTA.PolizaDetalle R WHERE R.FKIdDetalleOriginal_CONTA=D.PKIdPolizaDetalle AND R.Activo=1);''')
reversal = replace(reversal, '''                FKIdPolizaReversion_CONTA,
                Etapas,''', '''                FKIdPolizaReversion_CONTA,
                FKIdEtapaOriginal_CONTA,
                Etapas,''')
reversal = replace(reversal, '''                @PKIdRegreso,
                @PKIdPolizaOriginal,
                @PKIdPolizaReversion,
                @Etapas,''', '''                @PKIdRegreso,
                @PolizaGeneralOrigen,
                @PKIdPolizaReversion,
                @EtapaOriginalId,
                @Etapas,''')
anchor = '        COMMIT TRANSACTION;'
# There are two commits: an idempotent early return and the successful completion.
pos = reversal.rfind(anchor)
reversal = reversal[:pos] + '''        DECLARE @PolizaGeneral int;
        EXEC CONTA.SP_UnificarPolizaRequisicion @PKIdRequisicion,@FKIdEmpresa_SIS,@IdUser,@PolizaGeneral OUTPUT;

''' + reversal[pos:]

out = ROOT / 'Scripts/20261210_PolizaUnica_Generadores.sql'
out.write_text('SET ANSI_NULLS ON;\nSET QUOTED_IDENTIFIER ON;\nGO\n' +
               '\nGO\n'.join([receipt, exit_sql, baja, reversal]) + '\nGO\n', encoding='utf-8')
print(f'Prepared {out.relative_to(ROOT)}')

reports = []
names = ['CONTA.SP_SaldoMensual', 'CONTA.SPR_Get_Balanza', 'CONTA.SPR_LibroDiario',
         'CONTA.SPR_LibroMayor', 'CONTA.SPR_RepAuxiliares', 'CONTA.SPR_RepEstatCuentaBancario',
         'CONTA.SPR_RepEstatCuentaCuPa', 'CONTA.SPR_EstadoAnaliticoActivo_DevEx', 'CONTA.VW_CUENTAS_LibroMayor']
for name in names:
    text = (BACKUP / (name + '.sql')).read_text(encoding='utf-8-sig').strip()
    if text == 'NULL':
        continue
    text = re.sub(r'\bCREATE\s+(?:OR\s+ALTER\s+)?(PROCEDURE|VIEW)', r'CREATE OR ALTER \1', text, count=1, flags=re.I)
    # Only read sources change. DML destinations, manual journals and the general
    # journal's own report continue to use the real canonical tables.
    pattern = r'(\b(?:FROM|JOIN)\s+)(?:\[?CONTA\]?\s*\.\s*)?\[?Poliza(Detalle)?\]?(?!\w)'
    text, count = re.subn(pattern, lambda m: m[1] + ('CONTA.Vw_DetalleContabilizacion' if m[2] else 'CONTA.Vw_PolizaContabilizacion'), text, flags=re.I)
    if count:
        reports.append(text)
report_out = ROOT / 'Scripts/20261210_PolizaUnica_ReportesPeriodo.sql'
report_out.write_text('SET ANSI_NULLS ON;\nSET QUOTED_IDENTIFIER ON;\nGO\n' + '\nGO\n'.join(reports) + '\nGO\n', encoding='utf-8')
print(f'Prepared {report_out.relative_to(ROOT)} ({len(reports)} definitions)')
