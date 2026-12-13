/* Reversa: reconocer una provision contabilizada aunque aun no tenga cobro,
   e incluir la liberacion de remanente al deshacer el compromiso completo.
   Conserva el bloqueo de Almacen y todos los controles de ramas compartidas. */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @sql nvarchar(max) = OBJECT_DEFINITION(OBJECT_ID(N'PRES.SP_RegresarChequeASolicitudSuficiencia'));
IF @sql IS NULL THROW 51000, 'No existe el procedimiento de reversa esperado.', 1;
DECLARE @old nvarchar(max) = N'AND C.Estatus >= 2;';
DECLARE @new nvarchar(max) = N'AND (C.Estatus >= 2 OR EXISTS
          (SELECT 1 FROM CONTA.Poliza P
           WHERE P.PKIdPoliza = C.FKIdPoliza_CONTA
             AND P.Activo = 1 AND P.Autorizado = 1));';
IF CHARINDEX(@new, @sql) = 0
BEGIN
    IF CHARINDEX(@old, @sql) = 0 THROW 51000, 'La precondicion del cheque cambio. Revisar el procedimiento.', 1;
    SET @sql = REPLACE(@sql, @old, @new);
END;
DECLARE @anchor nvarchar(max) = N'DECLARE @Polizas TABLE';
IF CHARINDEX(N'SELECT FKIdPolizaLiberacion_CONTA', @sql) = 0
BEGIN
    IF CHARINDEX(@anchor, @sql) = 0 THROW 51000, 'No se encontro la seleccion de polizas esperada.', 1;
    SET @sql = REPLACE(@sql, @anchor, N'INSERT INTO @EtapasPoliza (FKIdPoliza_CONTA, Etapa)
        SELECT FKIdPolizaLiberacion_CONTA, N''Liberacion de remanente''
        FROM PRES.Contrato
        WHERE PKIdContrato = @PKIdContrato AND FKIdPolizaLiberacion_CONTA IS NOT NULL;

        DECLARE @Polizas TABLE');
END;
IF CHARINDEX(N'REVERSA_BIENES_PATRIMONIALES', @sql) = 0
BEGIN
    IF CHARINDEX(N'UPDATE ORCO.Requisicion', @sql) = 0 THROW 51000, 'No se encontro la reapertura de requisicion.', 1;
    SET @sql = REPLACE(@sql, N'UPDATE ORCO.Requisicion', N'-- REVERSA_BIENES_PATRIMONIALES: conservar el bien y su vinculo historico con la compra.
        IF EXISTS (
            SELECT 1 FROM ALMA.Bien B WITH (UPDLOCK, HOLDLOCK)
            JOIN ORCO.OrdenCompraDetalle D ON D.PKIdOrdenCompraDetalle = B.FKIdDetalleOrdenCompra_ORCO
            WHERE D.FKIdOrdenCompra_ORCO = @PKIdOrdenCompra AND B.Activo = 1
              AND (B.FKIdEmpresa_SIS <> @FKIdEmpresa_SIS OR B.EstaResguardado = 1
                   OR EXISTS (SELECT 1 FROM ALMA.ResguardoDetalle R WHERE R.FKIdBien_ALMA=B.PKIdBien AND R.Activo=1)
                   OR EXISTS (SELECT 1 FROM ALMA.Bajas X WHERE X.FKIdBien_ALMA=B.PKIdBien AND X.Activo=1)))
            THROW 51016, ''Libere los resguardos y resuelva las bajas antes de revertir los bienes de la compra.'', 1;

        UPDATE B SET Activo=0, FechaModificacion=SYSDATETIME(), UsuarioModificacion=@IdUser
        FROM ALMA.Bien B
        JOIN ORCO.OrdenCompraDetalle D ON D.PKIdOrdenCompraDetalle=B.FKIdDetalleOrdenCompra_ORCO
        WHERE D.FKIdOrdenCompra_ORCO=@PKIdOrdenCompra AND B.FKIdEmpresa_SIS=@FKIdEmpresa_SIS AND B.Activo=1;

        UPDATE ORCO.Requisicion');
END;
SET @sql = REPLACE(@sql, N'CREATE PROCEDURE PRES.SP_RegresarChequeASolicitudSuficiencia', N'ALTER PROCEDURE PRES.SP_RegresarChequeASolicitudSuficiencia');
BEGIN TRANSACTION;
EXEC sys.sp_executesql @sql;
COMMIT TRANSACTION;
