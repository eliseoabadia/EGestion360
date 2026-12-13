/* Una cabecera por requisicion. Las cabeceras absorbidas se conservan completas
   en PolizaEtapa; los renglones conservan su PK, referencias y auditoria. */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
GO
IF COL_LENGTH('ORCO.Requisicion','FKIdPoliza_CONTA') IS NULL
    ALTER TABLE ORCO.Requisicion ADD FKIdPoliza_CONTA int NULL;
IF COL_LENGTH('ORCO.Cotizacion','FKIdPoliza_CONTA') IS NULL
    ALTER TABLE ORCO.Cotizacion ADD FKIdPoliza_CONTA int NULL;
IF OBJECT_ID('CONTA.PolizaRequisicion','U') IS NULL
BEGIN
    CREATE TABLE CONTA.PolizaRequisicion (
        FKIdRequisicion_ORCO int NOT NULL PRIMARY KEY REFERENCES ORCO.Requisicion(PKIdRequisicion),
        FKIdEmpresa_SIS int NOT NULL REFERENCES SIS.Empresa(PKIdEmpresa),
        FKIdPoliza_CONTA int NOT NULL UNIQUE REFERENCES CONTA.Poliza(PKIdPoliza),
        FechaCreacion datetime2 NOT NULL DEFAULT SYSDATETIME(),
        UsuarioCreacion int NOT NULL REFERENCES SIS.Usuario(PKIdUsuario));
END;
IF OBJECT_ID('CONTA.PolizaEtapa','U') IS NULL
BEGIN
    CREATE TABLE CONTA.PolizaEtapa (
        PKIdPolizaEtapa int IDENTITY PRIMARY KEY,
        FKIdPoliza_CONTA int NOT NULL REFERENCES CONTA.Poliza(PKIdPoliza),
        PolizaOrigenId int NOT NULL UNIQUE,
        ClaveOrigen nvarchar(100) NOT NULL,
        Concepto nvarchar(max) NOT NULL,
        FechaContable datetime NOT NULL,
        FKIdAnio_SIS int NOT NULL,
        FKIdMes_SIS int NOT NULL,
        FKIdTipoPoliza_SIS int NOT NULL,
        Autorizado bit NOT NULL,
        EsReversa bit NOT NULL,
        CabeceraOriginalJson nvarchar(max) NOT NULL CHECK(ISJSON(CabeceraOriginalJson)=1),
        DocumentosJson nvarchar(max) NOT NULL CHECK(ISJSON(DocumentosJson)=1),
        FechaMigracion datetime2 NOT NULL DEFAULT SYSDATETIME(),
        UsuarioMigracion int NOT NULL REFERENCES SIS.Usuario(PKIdUsuario));
END;
IF OBJECT_ID('CONTA.PolizaMovimientoEtapa','U') IS NULL
BEGIN
    CREATE TABLE CONTA.PolizaMovimientoEtapa (
        FKIdPolizaDetalle_CONTA int NOT NULL PRIMARY KEY REFERENCES CONTA.PolizaDetalle(PKIdPolizaDetalle),
        FKIdPolizaEtapa_CONTA int NOT NULL REFERENCES CONTA.PolizaEtapa(PKIdPolizaEtapa));
END;
IF COL_LENGTH('CONTA.PolizaEtapa','FechaAutorizacionActual') IS NULL
    ALTER TABLE CONTA.PolizaEtapa ADD FechaAutorizacionActual datetime2 NULL,UsuarioAutorizacionActual int NULL;
IF OBJECT_ID('CONTA.PolizaReferenciaMigrada','U') IS NULL
BEGIN
    CREATE TABLE CONTA.PolizaReferenciaMigrada (
        PKIdReferenciaMigrada bigint IDENTITY PRIMARY KEY,
        FKIdPolizaEtapa_CONTA int NOT NULL REFERENCES CONTA.PolizaEtapa(PKIdPolizaEtapa),
        Tabla nvarchar(520) NOT NULL,Columna sysname NOT NULL,
        RegistroOriginalJson nvarchar(max) NOT NULL CHECK(ISJSON(RegistroOriginalJson)=1),
        FechaMigracion datetime2 NOT NULL DEFAULT SYSDATETIME());
END;
IF COL_LENGTH('CONTA.PolizaDetalle','FKIdDetalleOriginal_CONTA') IS NULL
    ALTER TABLE CONTA.PolizaDetalle ADD FKIdDetalleOriginal_CONTA int NULL
        REFERENCES CONTA.PolizaDetalle(PKIdPolizaDetalle);
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID('CONTA.PolizaDetalle') AND name='UX_PolizaDetalle_ReversaActiva')
    EXEC(N'CREATE UNIQUE INDEX UX_PolizaDetalle_ReversaActiva ON CONTA.PolizaDetalle(FKIdDetalleOriginal_CONTA) WHERE FKIdDetalleOriginal_CONTA IS NOT NULL AND Activo=1');
IF COL_LENGTH('PRES.RegresoChequeSuficienciaPoliza','FKIdEtapaOriginal_CONTA') IS NULL
    ALTER TABLE PRES.RegresoChequeSuficienciaPoliza ADD FKIdEtapaOriginal_CONTA int NULL REFERENCES CONTA.PolizaEtapa(PKIdPolizaEtapa);
IF COL_LENGTH('PRES.RegresoChequeSuficienciaPoliza','FKIdEtapaReversion_CONTA') IS NULL
    ALTER TABLE PRES.RegresoChequeSuficienciaPoliza ADD FKIdEtapaReversion_CONTA int NULL REFERENCES CONTA.PolizaEtapa(PKIdPolizaEtapa);
IF EXISTS(SELECT 1 FROM sys.key_constraints WHERE parent_object_id=OBJECT_ID('PRES.RegresoChequeSuficienciaPoliza') AND name='UQ_RegresoChequeSuficienciaPoliza_Original')
    ALTER TABLE PRES.RegresoChequeSuficienciaPoliza DROP CONSTRAINT UQ_RegresoChequeSuficienciaPoliza_Original;
IF EXISTS(SELECT 1 FROM sys.key_constraints WHERE parent_object_id=OBJECT_ID('PRES.RegresoChequeSuficienciaPoliza') AND name='UQ_RegresoChequeSuficienciaPoliza_Reversion')
    ALTER TABLE PRES.RegresoChequeSuficienciaPoliza DROP CONSTRAINT UQ_RegresoChequeSuficienciaPoliza_Reversion;
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID('PRES.RegresoChequeSuficienciaPoliza') AND name='UX_Reversa_Etapa')
    EXEC(N'CREATE UNIQUE INDEX UX_Reversa_Etapa ON PRES.RegresoChequeSuficienciaPoliza(FKIdEtapaReversion_CONTA) WHERE FKIdEtapaReversion_CONTA IS NOT NULL');
GO
CREATE OR ALTER VIEW CONTA.Vw_PolizaOrigenRequisicion AS
    SELECT R.PKIdRequisicion AS RequisicionId,R.FKIdEmpresa_SIS AS EmpresaId,R.FKIdPoliza_CONTA AS PolizaId,
           CAST('Requisicion' AS nvarchar(40)) AS Documento,R.PKIdRequisicion AS DocumentoId FROM ORCO.Requisicion R
    UNION ALL SELECT C.FKIdRequisicion_ORCO,R.FKIdEmpresa_SIS,C.FKIdPoliza_CONTA,'Cotizacion',C.PKIdCotizacion FROM ORCO.Cotizacion C JOIN ORCO.Requisicion R ON R.PKIdRequisicion=C.FKIdRequisicion_ORCO
    UNION ALL SELECT O.FKIdRequisicion_ORCO,O.FKIdEmpresa_SIS,O.FKIdPoliza_CONTA,'OrdenCompra',O.PKIdOrdenCompra FROM ORCO.OrdenCompra O
    UNION ALL SELECT S.FKIdRequisicion_ORCO,C.FKIdEmpresa_SIS,C.FKIdPoliza_CONTA,'Contrato',C.PKIdContrato
        FROM PRES.Contrato C JOIN PRES.AutorizacionSuficiencia A ON A.PKIdAutorizacionSuficiencia=C.FKIdAutorizacionSuficiencia_PRES
        JOIN PRES.SolicitudSuficiencia S ON S.PKIdSolicitudSuficiencia=A.FKIdSolicitudSuficiencia_PRES
    UNION ALL SELECT S.FKIdRequisicion_ORCO,C.FKIdEmpresa_SIS,C.FKIdPolizaLiberacion_CONTA,'LiberacionRemanente',C.PKIdContrato
        FROM PRES.Contrato C JOIN PRES.AutorizacionSuficiencia A ON A.PKIdAutorizacionSuficiencia=C.FKIdAutorizacionSuficiencia_PRES
        JOIN PRES.SolicitudSuficiencia S ON S.PKIdSolicitudSuficiencia=A.FKIdSolicitudSuficiencia_PRES
    UNION ALL SELECT S.FKIdRequisicion_ORCO,F.FKIdEmpresa_SIS,F.FKIdPoliza_CONTA,'Factura',F.PKIdFactura
        FROM PRES.Factura F JOIN PRES.Contrato C ON C.PKIdContrato=F.FKIdContrato_PRES
        JOIN PRES.AutorizacionSuficiencia A ON A.PKIdAutorizacionSuficiencia=C.FKIdAutorizacionSuficiencia_PRES
        JOIN PRES.SolicitudSuficiencia S ON S.PKIdSolicitudSuficiencia=A.FKIdSolicitudSuficiencia_PRES
    UNION ALL SELECT S.FKIdRequisicion_ORCO,L.FKIdEmpresa_SIS,L.FKIdPoliza_CONTA,'CLC',L.PKIdCLC
        FROM PRES.CLC L JOIN PRES.Contrato C ON C.PKIdContrato=L.FKIdContrato_PRES
        JOIN PRES.AutorizacionSuficiencia A ON A.PKIdAutorizacionSuficiencia=C.FKIdAutorizacionSuficiencia_PRES
        JOIN PRES.SolicitudSuficiencia S ON S.PKIdSolicitudSuficiencia=A.FKIdSolicitudSuficiencia_PRES
    UNION ALL SELECT S.FKIdRequisicion_ORCO,Q.FKIdEmpresa_SIS,Q.FKIdPoliza_CONTA,'Cheque',Q.PKIdCheque
        FROM PRES.Cheque Q JOIN PRES.CLC L ON L.PKIdCLC=Q.FKIdCLC_PRES JOIN PRES.Contrato C ON C.PKIdContrato=L.FKIdContrato_PRES
        JOIN PRES.AutorizacionSuficiencia A ON A.PKIdAutorizacionSuficiencia=C.FKIdAutorizacionSuficiencia_PRES
        JOIN PRES.SolicitudSuficiencia S ON S.PKIdSolicitudSuficiencia=A.FKIdSolicitudSuficiencia_PRES
    UNION ALL SELECT O.FKIdRequisicion_ORCO,S.FKIdEmpresa_SIS,S.FKIdPoliza_CONTA,'SalidaAlmacen',S.PKIdSolicitudSalida
        FROM ALMA.SolicitudSalida S JOIN ALMA.DetalleSolicitudSalida D ON D.FKIdSolicitudSalida_ALMA=S.PKIdSolicitudSalida
        JOIN ALMA.Almacen A ON A.PKIdAlmacen=D.FKIdAlmacen_ALMA
        JOIN ORCO.OrdenCompraDetalle L ON L.PKIdOrdenCompraDetalle=A.FKIdDetalleOrdenCompra_ORCO
        JOIN ORCO.OrdenCompra O ON O.PKIdOrdenCompra=L.FKIdOrdenCompra_ORCO
    UNION ALL SELECT O.FKIdRequisicion_ORCO,B.FKIdEmpresa_SIS,X.FKIdPoliza_CONTA,'BajaPatrimonial',X.PKIdBaja
        FROM ALMA.Bajas X JOIN ALMA.Bien B ON B.PKIdBien=X.FKIdBien_ALMA
        JOIN ORCO.OrdenCompraDetalle L ON L.PKIdOrdenCompraDetalle=B.FKIdDetalleOrdenCompra_ORCO
        JOIN ORCO.OrdenCompra O ON O.PKIdOrdenCompra=L.FKIdOrdenCompra_ORCO
    UNION ALL SELECT R.FKIdRequisicion_ORCO,R.FKIdEmpresa_SIS,L.FKIdPolizaReversion_CONTA,'ReversaCheque',R.PKIdRegresoChequeSuficiencia
        FROM PRES.RegresoChequeSuficiencia R JOIN PRES.RegresoChequeSuficienciaPoliza L ON L.FKIdRegresoChequeSuficiencia_PRES=R.PKIdRegresoChequeSuficiencia;
GO
CREATE OR ALTER PROCEDURE CONTA.SP_UnificarPolizaRequisicion
    @RequisicionId int,@EmpresaId int,@UsuarioId int,@PolizaId int=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF @@TRANCOUNT=0 THROW 51100,'La poliza general requiere la transaccion del proceso.',1;
    DECLARE @Anio int,@Fecha datetime,@Result int;
    DECLARE @Resource nvarchar(255)=CONCAT(N'CONTA.PolizaRequisicion:',@EmpresaId,':',@RequisicionId);
    EXEC @Result=sys.sp_getapplock @Resource=@Resource,@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=15000;
    IF @Result<0 THROW 51100,'No se pudo bloquear la consolidacion de polizas.',1;
    SELECT @Anio=FKIdAnio_SIS,@Fecha=FechaRequisicion FROM ORCO.Requisicion WITH(UPDLOCK,HOLDLOCK)
        WHERE PKIdRequisicion=@RequisicionId AND FKIdEmpresa_SIS=@EmpresaId;
    IF @Anio IS NULL THROW 51100,'La requisicion no pertenece a la empresa o no tiene ejercicio.',1;
    SELECT @PolizaId=FKIdPoliza_CONTA FROM CONTA.PolizaRequisicion WHERE FKIdRequisicion_ORCO=@RequisicionId AND FKIdEmpresa_SIS=@EmpresaId;
    IF @PolizaId IS NULL
    BEGIN
        INSERT CONTA.Poliza(FKIdAnio_SIS,FKIdMes_SIS,FKIdTipoPoliza_SIS,ClavePoliza,NombrePoliza,FechaPoliza,EstaBalanceado,Activo,FechaCreacion,UsuarioCreacion,PermitirModificar,Autorizado)
        VALUES(@Anio,MONTH(@Fecha),4,CONCAT('PG-',@Anio,'-',@RequisicionId),CONCAT('Poliza general de requisicion ',@RequisicionId),@Fecha,1,1,SYSDATETIME(),@UsuarioId,0,0);
        SET @PolizaId=SCOPE_IDENTITY();
        INSERT CONTA.PolizaRequisicion(FKIdRequisicion_ORCO,FKIdEmpresa_SIS,FKIdPoliza_CONTA,UsuarioCreacion) VALUES(@RequisicionId,@EmpresaId,@PolizaId,@UsuarioId);
    END;
    SELECT DISTINCT V.PolizaId INTO #Origenes FROM CONTA.Vw_PolizaOrigenRequisicion V
        WHERE V.RequisicionId=@RequisicionId AND V.EmpresaId=@EmpresaId AND V.PolizaId IS NOT NULL AND V.PolizaId<>@PolizaId;
    IF EXISTS(SELECT 1 FROM #Origenes) AND EXISTS(
        SELECT 1 FROM SIS.EnvioWorkflow W WITH(UPDLOCK,HOLDLOCK)
        WHERE W.Proceso='POLIZA_FIRMA' AND W.Estado IN('PROCESANDO','ENVIADO')
          AND (W.EntidadId=@PolizaId OR EXISTS(SELECT 1 FROM #Origenes O WHERE O.PolizaId=W.EntidadId)))
        THROW 51116,'La poliza tiene un envio a firma activo. Rechace o devuelva el envio antes de agregar etapas.',1;
    IF EXISTS(SELECT 1 FROM #Origenes O JOIN CONTA.Vw_PolizaOrigenRequisicion V ON V.PolizaId=O.PolizaId
              WHERE V.RequisicionId<>@RequisicionId OR V.EmpresaId<>@EmpresaId)
        THROW 51101,'Una cabecera es compartida por otra requisicion. No se puede absorber.',1;
    INSERT CONTA.PolizaEtapa(FKIdPoliza_CONTA,PolizaOrigenId,ClaveOrigen,Concepto,FechaContable,FKIdAnio_SIS,FKIdMes_SIS,FKIdTipoPoliza_SIS,Autorizado,EsReversa,CabeceraOriginalJson,DocumentosJson,UsuarioMigracion)
        SELECT @PolizaId,P.PKIdPoliza,P.ClavePoliza,P.NombrePoliza,P.FechaPoliza,P.FKIdAnio_SIS,P.FKIdMes_SIS,P.FKIdTipoPoliza_SIS,ISNULL(P.Autorizado,0),
            CASE WHEN EXISTS(SELECT 1 FROM CONTA.Vw_PolizaOrigenRequisicion V WHERE V.PolizaId=P.PKIdPoliza AND V.Documento='ReversaCheque') THEN 1 ELSE 0 END,
            (SELECT P.* FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),
            (SELECT DISTINCT V.Documento,V.DocumentoId FROM CONTA.Vw_PolizaOrigenRequisicion V WHERE V.PolizaId=P.PKIdPoliza FOR JSON PATH),@UsuarioId
        FROM CONTA.Poliza P JOIN #Origenes O ON O.PolizaId=P.PKIdPoliza
        WHERE NOT EXISTS(SELECT 1 FROM CONTA.PolizaEtapa E WHERE E.PolizaOrigenId=P.PKIdPoliza);
    INSERT CONTA.PolizaMovimientoEtapa(FKIdPolizaDetalle_CONTA,FKIdPolizaEtapa_CONTA)
        SELECT D.PKIdPolizaDetalle,E.PKIdPolizaEtapa FROM CONTA.PolizaDetalle D JOIN #Origenes O ON O.PolizaId=D.FKIdPoliza_CONTA
        JOIN CONTA.PolizaEtapa E ON E.PolizaOrigenId=O.PolizaId
        WHERE NOT EXISTS(SELECT 1 FROM CONTA.PolizaMovimientoEtapa M WHERE M.FKIdPolizaDetalle_CONTA=D.PKIdPolizaDetalle);
    -- Guardar la identidad de cada lote antes de actualizar las FK antiguas.
    UPDATE L SET FKIdEtapaOriginal_CONTA=COALESCE(L.FKIdEtapaOriginal_CONTA,E.PKIdPolizaEtapa),
                 FKIdEtapaReversion_CONTA=COALESCE(L.FKIdEtapaReversion_CONTA,R.PKIdPolizaEtapa)
        FROM PRES.RegresoChequeSuficienciaPoliza L
        LEFT JOIN CONTA.PolizaEtapa E ON E.PolizaOrigenId=L.FKIdPolizaOriginal_CONTA
        LEFT JOIN CONTA.PolizaEtapa R ON R.PolizaOrigenId=L.FKIdPolizaReversion_CONTA
        WHERE E.FKIdPoliza_CONTA=@PolizaId OR R.FKIdPoliza_CONTA=@PolizaId;
    -- Las reversas historicas no tenian FK al renglon compensado. Emparejar
    -- multiplicidades dentro del lote, conservando todos los IDs existentes.
    ;WITH Filas AS (
        SELECT D.*,ROW_NUMBER() OVER(PARTITION BY D.FKIdPoliza_CONTA,D.FKIdCuentaContable_CONTA,
               ISNULL(D.ImporteDebe,0),ISNULL(D.ImporteHaber,0),D.FKIdTipoDetallePoliza_SIS ORDER BY D.PKIdPolizaDetalle) AS N
        FROM CONTA.PolizaDetalle D)
    UPDATE R SET FKIdDetalleOriginal_CONTA=O.PKIdPolizaDetalle
        FROM Filas R JOIN PRES.RegresoChequeSuficienciaPoliza L ON L.FKIdPolizaReversion_CONTA=R.FKIdPoliza_CONTA
        JOIN Filas O ON O.FKIdPoliza_CONTA=L.FKIdPolizaOriginal_CONTA AND O.FKIdCuentaContable_CONTA=R.FKIdCuentaContable_CONTA
          AND ISNULL(O.ImporteDebe,0)=ISNULL(R.ImporteHaber,0) AND ISNULL(O.ImporteHaber,0)=ISNULL(R.ImporteDebe,0)
          AND R.FKIdTipoDetallePoliza_SIS=CASE O.FKIdTipoDetallePoliza_SIS WHEN 1 THEN 2 WHEN 2 THEN 1 WHEN 3 THEN 4 WHEN 4 THEN 3 ELSE O.FKIdTipoDetallePoliza_SIS END
          AND R.N=O.N
        WHERE R.FKIdDetalleOriginal_CONTA IS NULL AND EXISTS(SELECT 1 FROM #Origenes S WHERE S.PolizaId=R.FKIdPoliza_CONTA);
    -- Todas las FK reales, incluidos detalles y referencias del expediente, siguen a la cabecera general.
    DECLARE @Tabla nvarchar(520),@Columna sysname,@Sql nvarchar(max);
    DECLARE Referencias CURSOR LOCAL FAST_FORWARD FOR
        SELECT QUOTENAME(OBJECT_SCHEMA_NAME(F.parent_object_id))+'.'+QUOTENAME(OBJECT_NAME(F.parent_object_id)),C.name
        FROM sys.foreign_key_columns F JOIN sys.columns C ON C.object_id=F.parent_object_id AND C.column_id=F.parent_column_id
        WHERE F.referenced_object_id=OBJECT_ID('CONTA.Poliza')
          AND F.parent_object_id NOT IN(OBJECT_ID('CONTA.PolizaEtapa'),OBJECT_ID('CONTA.PolizaRequisicion'));
    OPEN Referencias; FETCH NEXT FROM Referencias INTO @Tabla,@Columna;
    WHILE @@FETCH_STATUS=0
    BEGIN
        SET @Sql=N'INSERT CONTA.PolizaReferenciaMigrada(FKIdPolizaEtapa_CONTA,Tabla,Columna,RegistroOriginalJson)
            SELECT E.PKIdPolizaEtapa,@TableName,@ColumnName,(SELECT T.* FOR JSON PATH,WITHOUT_ARRAY_WRAPPER)
            FROM '+@Tabla+N' T JOIN #Origenes O ON T.'+QUOTENAME(@Columna)+N'=O.PolizaId
            JOIN CONTA.PolizaEtapa E ON E.PolizaOrigenId=O.PolizaId;
            UPDATE T SET '+QUOTENAME(@Columna)+N'=@Id FROM '+@Tabla+N' T JOIN #Origenes O ON T.'+QUOTENAME(@Columna)+N'=O.PolizaId;';
        EXEC sys.sp_executesql @Sql,N'@Id int,@TableName nvarchar(520),@ColumnName sysname',@Id=@PolizaId,@TableName=@Tabla,@ColumnName=@Columna;
        FETCH NEXT FROM Referencias INTO @Tabla,@Columna;
    END;
    CLOSE Referencias; DEALLOCATE Referencias;
    INSERT CONTA.PolizaReferenciaMigrada(FKIdPolizaEtapa_CONTA,Tabla,Columna,RegistroOriginalJson)
        SELECT E.PKIdPolizaEtapa,N'[SIS].[EnvioWorkflow]',N'EntidadId',(SELECT W.* FOR JSON PATH,WITHOUT_ARRAY_WRAPPER)
        FROM SIS.EnvioWorkflow W JOIN #Origenes O ON O.PolizaId=W.EntidadId
        JOIN CONTA.PolizaEtapa E ON E.PolizaOrigenId=O.PolizaId WHERE W.Proceso='POLIZA_FIRMA';
    -- Los adjuntos usan una referencia polimorfica, no una FK SQL.
    INSERT CONTA.PolizaReferenciaMigrada(FKIdPolizaEtapa_CONTA,Tabla,Columna,RegistroOriginalJson)
        SELECT E.PKIdPolizaEtapa,N'[SIS].[Documento]',N'EntidadId',(SELECT D.* FOR JSON PATH,WITHOUT_ARRAY_WRAPPER)
        FROM SIS.Documento D JOIN #Origenes O ON O.PolizaId=D.EntidadId
        JOIN CONTA.PolizaEtapa E ON E.PolizaOrigenId=O.PolizaId
        WHERE D.Modulo='Contabilidad' AND D.SubModulo='Polizas' AND D.Controlador='Poliza';
    UPDATE D SET EntidadId=@PolizaId FROM SIS.Documento D JOIN #Origenes O ON O.PolizaId=D.EntidadId
        WHERE D.Modulo='Contabilidad' AND D.SubModulo='Polizas' AND D.Controlador='Poliza';
    UPDATE ORCO.Requisicion SET FKIdPoliza_CONTA=@PolizaId WHERE PKIdRequisicion=@RequisicionId;
    UPDATE ORCO.Cotizacion SET FKIdPoliza_CONTA=@PolizaId WHERE FKIdRequisicion_ORCO=@RequisicionId;
    -- La OC conoce el folio general desde su creacion. La contabilizacion se verifica por lote, no por esta FK.
    UPDATE ORCO.OrdenCompra SET FKIdPoliza_CONTA=@PolizaId WHERE FKIdRequisicion_ORCO=@RequisicionId AND FKIdEmpresa_SIS=@EmpresaId;
    IF EXISTS(SELECT 1 FROM CONTA.PolizaDetalle D JOIN #Origenes O ON O.PolizaId=D.FKIdPoliza_CONTA)
        THROW 51102,'Quedan detalles sin trasladar a la poliza general.',1;
    DELETE P FROM CONTA.Poliza P JOIN #Origenes O ON O.PolizaId=P.PKIdPoliza;
    UPDATE CONTA.Poliza SET EstaBalanceado=CASE WHEN ABS(ISNULL((SELECT SUM(ISNULL(D.ImporteDebe,0)-ISNULL(D.ImporteHaber,0)) FROM CONTA.PolizaDetalle D WHERE D.FKIdPoliza_CONTA=@PolizaId AND D.Activo=1),0))<0.005 THEN 1 ELSE 0 END,
        Autorizado=CASE WHEN EXISTS(SELECT 1 FROM CONTA.PolizaEtapa E WHERE E.FKIdPoliza_CONTA=@PolizaId)
            AND NOT EXISTS(SELECT 1 FROM CONTA.PolizaEtapa E WHERE E.FKIdPoliza_CONTA=@PolizaId AND E.Autorizado=0) THEN 1 ELSE 0 END,
        PermitirModificar=0,
        FechaModificacion=SYSDATETIME(),UsuarioModificacion=@UsuarioId WHERE PKIdPoliza=@PolizaId;
END;
GO
CREATE OR ALTER TRIGGER ORCO.TR_Requisicion_PolizaGeneral ON ORCO.Requisicion AFTER INSERT AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Req int,@Empresa int,@Usuario int;
    DECLARE Nuevas CURSOR LOCAL FAST_FORWARD FOR SELECT PKIdRequisicion,FKIdEmpresa_SIS,UsuarioCreacion FROM inserted;
    OPEN Nuevas; FETCH NEXT FROM Nuevas INTO @Req,@Empresa,@Usuario;
    WHILE @@FETCH_STATUS=0
    BEGIN
        EXEC CONTA.SP_UnificarPolizaRequisicion @Req,@Empresa,@Usuario;
        FETCH NEXT FROM Nuevas INTO @Req,@Empresa,@Usuario;
    END;
    CLOSE Nuevas; DEALLOCATE Nuevas;
END;
GO
CREATE OR ALTER TRIGGER CONTA.TR_Poliza_AutorizarEtapas ON CONTA.Poliza AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF UPDATE(Autorizado)
        UPDATE E SET Autorizado=1,FechaAutorizacionActual=COALESCE(I.FechaAutorizacion,SYSDATETIME()),
            UsuarioAutorizacionActual=COALESCE(I.UsuarioModificacion,I.UsuarioCreacion)
        FROM CONTA.PolizaEtapa E JOIN inserted I ON I.PKIdPoliza=E.FKIdPoliza_CONTA
        JOIN CONTA.PolizaRequisicion R ON R.FKIdPoliza_CONTA=I.PKIdPoliza
        WHERE I.Autorizado=1 AND E.Autorizado=0;
    UPDATE P SET PermitirModificar=0 FROM CONTA.Poliza P
        JOIN inserted I ON I.PKIdPoliza=P.PKIdPoliza JOIN CONTA.PolizaRequisicion R ON R.FKIdPoliza_CONTA=P.PKIdPoliza
        WHERE ISNULL(P.PermitirModificar,1)<>0;
END;
GO
CREATE OR ALTER TRIGGER ORCO.TR_Cotizacion_PolizaGeneral ON ORCO.Cotizacion AFTER INSERT, UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(FKIdRequisicion_ORCO) AND NOT UPDATE(FKIdPoliza_CONTA) RETURN;
    UPDATE C SET FKIdPoliza_CONTA=P.FKIdPoliza_CONTA FROM ORCO.Cotizacion C
        JOIN inserted I ON I.PKIdCotizacion=C.PKIdCotizacion
        JOIN CONTA.PolizaRequisicion P ON P.FKIdRequisicion_ORCO=I.FKIdRequisicion_ORCO
        WHERE ISNULL(C.FKIdPoliza_CONTA,0)<>P.FKIdPoliza_CONTA;
END;
GO
CREATE OR ALTER TRIGGER ORCO.TR_OrdenCompra_PolizaGeneral ON ORCO.OrdenCompra AFTER INSERT, UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(FKIdRequisicion_ORCO) RETURN;
    IF EXISTS(SELECT 1 FROM inserted I JOIN deleted D ON D.PKIdOrdenCompra=I.PKIdOrdenCompra
        CROSS APPLY (SELECT E.PKIdPolizaEtapa FROM CONTA.PolizaEtapa E
            CROSS APPLY OPENJSON(E.DocumentosJson) WITH(Documento nvarchar(40),DocumentoId int) J
            WHERE J.Documento='OrdenCompra' AND J.DocumentoId=I.PKIdOrdenCompra) E
        WHERE I.FKIdRequisicion_ORCO<>D.FKIdRequisicion_ORCO)
        THROW 51115,'Una OC contabilizada no puede cambiar de requisicion.',1;
    UPDATE O SET FKIdPoliza_CONTA=P.FKIdPoliza_CONTA FROM ORCO.OrdenCompra O
        JOIN inserted I ON I.PKIdOrdenCompra=O.PKIdOrdenCompra
        JOIN CONTA.PolizaRequisicion P ON P.FKIdRequisicion_ORCO=I.FKIdRequisicion_ORCO AND P.FKIdEmpresa_SIS=I.FKIdEmpresa_SIS
        WHERE ISNULL(O.FKIdPoliza_CONTA,0)<>P.FKIdPoliza_CONTA;
END;
GO
