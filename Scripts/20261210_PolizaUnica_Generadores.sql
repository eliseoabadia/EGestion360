SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [ALMA].[SP_CerrarRecepcionPatrimonial]
 @DetalleOrdenCompraId INT,@EmpresaId INT,@UsuarioId INT
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @@TRANCOUNT=0 THROW 51000,'La recepciÃ³n patrimonial debe ejecutarse dentro de una transacciÃ³n.',1;
 DECLARE @OrdenId INT,@PolizaId INT,@Abono INT,@Total DECIMAL(20,4),@Fecha DATE,@AnioId INT,@ProgramaId INT,@TipoGastoId INT;
 SELECT @OrdenId=oc.PKIdOrdenCompra,@Fecha=oc.FechaOrdenCompra,@PolizaId=oc.FKIdPoliza_CONTA,
        @ProgramaId=r.FKIdPrograma_PRES,@TipoGastoId=r.FKIdTipoGasto_PRES,@Abono=p.FKIdCuentaContable_SIS
 FROM ORCO.OrdenCompra oc WITH(UPDLOCK,HOLDLOCK)
 JOIN ORCO.OrdenCompraDetalle d ON d.FKIdOrdenCompra_ORCO=oc.PKIdOrdenCompra AND d.PKIdOrdenCompraDetalle=@DetalleOrdenCompraId AND d.Activo=1
 JOIN ORCO.Requisicion r ON r.PKIdRequisicion=oc.FKIdRequisicion_ORCO AND r.FKIdEmpresa_SIS=@EmpresaId AND r.Activo=1
 JOIN SIS.Proveedor p ON p.PKIdProveedor=oc.FKIdProveedor_SIS AND p.Activo=1
 WHERE oc.Activo=1 AND oc.FKIdEmpresa_SIS=@EmpresaId AND oc.FKIdEstatusOrdenCompra_ORCO IN(2,3,4,5);
 IF @OrdenId IS NULL THROW 51000,'La orden no pertenece a la empresa actual o no estÃ¡ autorizada.',1;
 IF EXISTS(SELECT 1 FROM ORCO.OrdenCompraDetalle d WHERE d.FKIdOrdenCompra_ORCO=@OrdenId AND d.Activo=1 AND
   (d.CantidadSolicitada<=0 OR d.CantidadRecibida<>d.CantidadSolicitada OR d.CantidadRecibida<>FLOOR(d.CantidadRecibida) OR
    (SELECT COUNT(*) FROM ALMA.Bien b WHERE b.FKIdDetalleOrdenCompra_ORCO=d.PKIdOrdenCompraDetalle AND b.Activo=1 AND b.FKIdEmpresa_SIS=@EmpresaId)<>d.CantidadRecibida))
 BEGIN
   UPDATE ORCO.OrdenCompra SET FKIdEstatusOrdenCompra_ORCO=3,FechaModificacion=SYSDATETIME(),UsuarioModificacion=@UsuarioId WHERE PKIdOrdenCompra=@OrdenId;
   RETURN;
 END;
 SELECT @AnioId=PKIdAnio FROM SIS.Anio WHERE Clave=YEAR(@Fecha) AND Activo=1;
 IF @AnioId IS NULL THROW 51000,'No existe ejercicio activo para la recepciÃ³n.',1;
 IF EXISTS (
     SELECT 1 FROM CONTA.PolizaEtapa E
     CROSS APPLY OPENJSON(E.DocumentosJson) WITH(Documento nvarchar(40),DocumentoId int) J
     WHERE J.Documento='OrdenCompra' AND J.DocumentoId=@OrdenId AND E.EsReversa=0)
     RETURN;
 SET @PolizaId=NULL;
 IF NOT EXISTS(SELECT 1 FROM CONTA.CuentaContable WHERE PKIdCuentaContable=@Abono AND Activo=1 AND FKIdEmpresa_SIS=@EmpresaId AND NivelCuenta=7 AND ClaveOrd LIKE '2 1 1 2%')
    THROW 51000,'El proveedor necesita una cuenta auxiliar activa de la empresa, naturaleza 2 1 1 2.',1;
 DECLARE @Lineas TABLE(Detalle int PRIMARY KEY,Cuenta int,Importe decimal(20,4));
 INSERT @Lineas(Detalle,Cuenta,Importe)
 SELECT d.PKIdOrdenCompraDetalle,mc.FKIdCuentaContableGasto,SUM(ISNULL(b.Costo,b.ValorActual))
 FROM ORCO.OrdenCompraDetalle d
 JOIN ALMA.Bien b ON b.FKIdDetalleOrdenCompra_ORCO=d.PKIdOrdenCompraDetalle AND b.Activo=1 AND b.FKIdEmpresa_SIS=@EmpresaId
 JOIN ALMA.TipoBien t ON t.PKIdTipoBien=d.FKIdTipoBien_ALMA AND t.Activo=1
 JOIN CONTA.Partida pa ON pa.PKIdPartida=t.FKIdPartida_CONTA AND pa.Activo=1 AND pa.Clave LIKE '5%'
 JOIN CONTA.MatrizConversion mc ON mc.FKIdAnio_SIS=@AnioId AND mc.FKIdPrograma_PRES=@ProgramaId
      AND mc.FKIdTipoGasto_PRES=@TipoGastoId AND mc.FKIdPartida_SIS=t.FKIdPartida_CONTA AND mc.Activo=1
 JOIN CONTA.CuentaContable c ON c.PKIdCuentaContable=mc.FKIdCuentaContableGasto AND c.Activo=1
      AND c.FKIdEmpresa_SIS=@EmpresaId AND c.NivelCuenta=7 AND c.ClaveOrd LIKE '1 2%'
 WHERE d.FKIdOrdenCompra_ORCO=@OrdenId AND d.Activo=1
 GROUP BY d.PKIdOrdenCompraDetalle,mc.FKIdCuentaContableGasto;
 IF (SELECT COUNT(*) FROM @Lineas)<>(SELECT COUNT(*) FROM ORCO.OrdenCompraDetalle WHERE FKIdOrdenCompra_ORCO=@OrdenId AND Activo=1)
 OR EXISTS(SELECT 1 FROM @Lineas WHERE Importe IS NULL OR Importe<=0)
    THROW 51000,'Cada renglÃ³n necesita una matriz de capital vÃ¡lida con cuenta de activo de la empresa.',1;
 SELECT @Total=SUM(Importe) FROM @Lineas;
 IF ISNULL(@Total,0)<=0 THROW 51000,'No hay importe patrimonial vÃ¡lido.',1;
 INSERT CONTA.Poliza(FKIdAnio_SIS,FKIdMes_SIS,FKIdTipoPoliza_SIS,ClavePoliza,NombrePoliza,FechaPoliza,
   EstaBalanceado,Activo,FechaCreacion,UsuarioCreacion,PermitirModificar,Autorizado)
 VALUES(@AnioId,MONTH(@Fecha),1,CONCAT('EP',@OrdenId),CONCAT('Entrada patrimonial OC ',@OrdenId),@Fecha,1,1,SYSDATETIME(),@UsuarioId,0,0);
 SET @PolizaId=SCOPE_IDENTITY();
 INSERT CONTA.PolizaDetalle(FKIdCuentaContable_CONTA,FKIdPoliza_CONTA,Descripcion,ImporteDebe,ImporteHaber,
   FKIdReferencia,FKIdTipoDetallePoliza_SIS,Activo,FechaCreacion,UsuarioCreacion)
 SELECT Cuenta,@PolizaId,CONCAT(N'Activo patrimonial adquirido, OC ',@OrdenId,N', detalle ',Detalle),Importe,0,@OrdenId,3,1,SYSDATETIME(),@UsuarioId FROM @Lineas;
 INSERT CONTA.PolizaDetalle(FKIdCuentaContable_CONTA,FKIdPoliza_CONTA,Descripcion,ImporteDebe,ImporteHaber,
   FKIdReferencia,FKIdTipoDetallePoliza_SIS,Activo,FechaCreacion,UsuarioCreacion)
 VALUES(@Abono,@PolizaId,N'ObligaciÃ³n con proveedor por bienes patrimoniales recibidos',0,@Total,@OrdenId,4,1,SYSDATETIME(),@UsuarioId);
 UPDATE ORCO.OrdenCompra SET FKIdPoliza_CONTA=@PolizaId,FKIdEstatusOrdenCompra_ORCO=4,
   FechaModificacion=SYSDATETIME(),UsuarioModificacion=@UsuarioId WHERE PKIdOrdenCompra=@OrdenId;
 UPDATE b SET esContabilizado=1,FechaModificacion=SYSDATETIME(),UsuarioModificacion=@UsuarioId
 FROM ALMA.Bien b JOIN ORCO.OrdenCompraDetalle d ON d.PKIdOrdenCompraDetalle=b.FKIdDetalleOrdenCompra_ORCO
 WHERE d.FKIdOrdenCompra_ORCO=@OrdenId AND b.Activo=1 AND b.FKIdEmpresa_SIS=@EmpresaId;
DECLARE @ReqGeneral int;
 SELECT @ReqGeneral=FKIdRequisicion_ORCO FROM ORCO.OrdenCompra WHERE PKIdOrdenCompra=@OrdenId;
 EXEC CONTA.SP_UnificarPolizaRequisicion @ReqGeneral,@EmpresaId,@UsuarioId,@PolizaId OUTPUT;
END;
GO
CREATE OR ALTER PROCEDURE [ALMA].[SP_CREATE_PolizaSalidaAlmacen]
    @PKIdSolicitudSalida INT,
    @IdUser INT = 1,
    @Error NVARCHAR(MAX) = NULL OUTPUT,
    @PKIdPoliza INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE
        @FechaSolicitud DATETIME,
        @Folio NVARCHAR(50),
        @FKIdAnio_SIS INT,
        @FKIdMes_SIS INT,
        @FKIdTipoPoliza_SIS INT = 1,
        @ClavePoliza NVARCHAR(10),
        @NombrePoliza NVARCHAR(255),
        @CuentaCargo INT,
        @CuentaAbono INT,
        @ReturnCode INT,
        @Mensaje NVARCHAR(4000),
        @StartedTransaction BIT = 0;

    -- Una nueva entrega registra su propio lote; nunca modifica lotes anteriores.
    DECLARE @PolizaGeneralAnterior int;


    DECLARE @Detalle TABLE
    (
        PKIdDetalleSolicitudSalida INT NOT NULL,
        CantidadEntregada DECIMAL(20, 4) NOT NULL,
        CostoUnitario DECIMAL(20, 4) NOT NULL,
        Importe DECIMAL(20, 4) NOT NULL,
        Descripcion NVARCHAR(600) NOT NULL
    );

    BEGIN TRY
        IF @@TRANCOUNT=0
        BEGIN
            BEGIN TRANSACTION;
            SET @StartedTransaction=1;
        END
        ELSE SAVE TRANSACTION SalidaAlmacenPolizaSave;
        SELECT
            @PolizaGeneralAnterior=ss.FKIdPoliza_CONTA,
            @FechaSolicitud = ss.FechaSolicitud,
            @Folio = ss.Folio,
            @PKIdPoliza = COALESCE(@PKIdPoliza, ss.FKIdPoliza_CONTA)
        FROM ALMA.SolicitudSalida ss WITH(UPDLOCK,HOLDLOCK)
        WHERE ss.PKIdSolicitudSalida = @PKIdSolicitudSalida
          AND ss.Activo = 1;

        IF @FechaSolicitud IS NULL
        BEGIN
            SET @Error = N'No existe la solicitud de salida o no esta activa.';
            GOTO Fail;
        END

        IF NOT EXISTS (
            SELECT 1
            FROM ALMA.SolicitudSalida ss WITH(UPDLOCK,HOLDLOCK)
            WHERE ss.PKIdSolicitudSalida = @PKIdSolicitudSalida
              AND ss.Activo = 1
              AND ISNULL(ss.Autorizado, 0) = 1
        )
        BEGIN
            SET @Error = N'La solicitud de salida debe estar autorizada para generar la poliza.';
            GOTO Fail;
        END

        SELECT @FKIdAnio_SIS = a.PKIdAnio
        FROM SIS.Anio a
        WHERE a.Clave = YEAR(@FechaSolicitud)
          AND a.Activo = 1;

        SET @FKIdMes_SIS = MONTH(@FechaSolicitud);

        IF @FKIdAnio_SIS IS NULL
        BEGIN
            SET @Error = N'No existe configuracion de anio para la fecha de la solicitud.';
            GOTO Fail;
        END

        SELECT @CuentaCargo = ce.FKIdCuentaContable_CONTA
        FROM CONTA.CuentaEspecial ce
        WHERE ce.Clave = N'SALIDA_ALMACEN_CUENTA_CARGO'
          AND ce.Activo = 1;

        SELECT @CuentaAbono = ce.FKIdCuentaContable_CONTA
        FROM CONTA.CuentaEspecial ce
        WHERE ce.Clave = N'SALIDA_ALMACEN_CUENTA_ABONO'
          AND ce.Activo = 1;

        IF @CuentaCargo IS NULL OR @CuentaAbono IS NULL
        BEGIN
            SET @Error = N'Falta configurar las cuentas especiales SALIDA_ALMACEN_CUENTA_CARGO y SALIDA_ALMACEN_CUENTA_ABONO.';
            GOTO Fail;
        END

        ;WITH BaseDetalle AS
        (
            SELECT
                d.PKIdDetalleSolicitudSalida,
                CAST(ISNULL(d.CantidadEntregada, 0) AS DECIMAL(20, 4)) AS CantidadEntregada,
                CAST(COALESCE(
                    NULLIF(alm.CostoUnitario, 0),
                    NULLIF(alm.Costo / NULLIF(alm.Cantidad + ISNULL(d.CantidadEntregada, 0), 0), 0),
                    (
                        SELECT AVG(CAST(COALESCE(
                            NULLIF(almAvg.CostoUnitario, 0),
                            NULLIF(almAvg.Costo / NULLIF(almAvg.Cantidad, 0), 0)
                        ) AS DECIMAL(20, 4)))
                        FROM ALMA.Almacen almAvg
                        WHERE almAvg.Activo = 1
                          AND almAvg.FKIdTipoBien_ALMA = d.FKIdTipoBien_ALMA
                          AND almAvg.FKIdDetalleOrdenCompra_ORCO IS NOT NULL
                          AND almAvg.Cantidad > 0
                    ),
                    0
                ) AS DECIMAL(20, 4)) AS CostoUnitario,
                tb.CodigoClave,
                tb.Descripcion AS TipoBienDescripcion
            FROM ALMA.DetalleSolicitudSalida d
            INNER JOIN ALMA.Almacen alm
                ON alm.PKIdAlmacen = d.FKIdAlmacen_ALMA
               AND alm.Activo = 1
            LEFT JOIN ALMA.TipoBien tb
                ON tb.PKIdTipoBien = d.FKIdTipoBien_ALMA
               AND tb.Activo = 1
            WHERE d.FKIdSolicitudSalida_ALMA = @PKIdSolicitudSalida
              AND d.Activo = 1
              AND ISNULL(d.CantidadEntregada, 0) > 0
        )
        INSERT INTO @Detalle
        (
            PKIdDetalleSolicitudSalida,
            CantidadEntregada,
            CostoUnitario,
            Importe,
            Descripcion
        )
        SELECT
            bd.PKIdDetalleSolicitudSalida,
            bd.CantidadEntregada,
            bd.CostoUnitario,
            CAST(bd.CantidadEntregada * bd.CostoUnitario AS DECIMAL(20, 4)),
            LEFT(CONCAT(
                N'Salida de almacen ',
                ISNULL(@Folio, CONVERT(NVARCHAR(20), @PKIdSolicitudSalida)),
                N' - ',
                ISNULL(bd.CodigoClave, N'SIN CLAVE'),
                N' ',
                ISNULL(bd.TipoBienDescripcion, N'SIN DESCRIPCION'),
                N' - Cantidad ',
                CONVERT(NVARCHAR(40), bd.CantidadEntregada)
            ), 600)
        FROM BaseDetalle bd;

        IF NOT EXISTS (SELECT 1 FROM @Detalle)
        BEGIN
            SET @Error = N'La solicitud no tiene detalles entregados para contabilizar.';
            GOTO Fail;
        END

        IF EXISTS (SELECT 1 FROM @Detalle WHERE CostoUnitario <= 0 OR Importe <= 0)
        BEGIN
            SET @Error = N'No se pudo determinar un costo valido para uno o mas bienes entregados.';
            GOTO Fail;
        END

        IF EXISTS(SELECT 1 FROM CONTA.PolizaRequisicion WHERE FKIdPoliza_CONTA=@PKIdPoliza)
            SET @PKIdPoliza=NULL;

        IF @PKIdPoliza IS NOT NULL
           AND NOT EXISTS (
                SELECT 1
                FROM CONTA.Poliza p
                WHERE p.PKIdPoliza = @PKIdPoliza
                  AND p.Activo = 1
           )
        BEGIN
            SET @PKIdPoliza = NULL;
        END

        IF @PKIdPoliza IS NOT NULL
           AND EXISTS (
                SELECT 1
                FROM CONTA.Poliza p
                WHERE p.PKIdPoliza = @PKIdPoliza
                  AND ISNULL(p.Autorizado, 0) = 1
           )
        BEGIN
            SET @Error = N'La poliza de la solicitud ya esta autorizada y no puede regenerarse.';
            GOTO Fail;
        END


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
                IF @StartedTransaction=1 COMMIT TRANSACTION;
                SET @StartedTransaction=0;
                SELECT ResultJson=(SELECT N'success' AS Tipo,N'La entrega ya fue contabilizada.' AS Mensaje,@PKIdPoliza AS Id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
                RETURN 0;
            END;
        END;

        SET @NombrePoliza = LEFT(CONCAT(N'Salida de almacen ', ISNULL(@Folio, CONVERT(NVARCHAR(20), @PKIdSolicitudSalida))), 255);



        IF @PKIdPoliza IS NULL
        BEGIN
            EXEC @ReturnCode = CONTA.SP_CREATE_ClavePoliza
                @FK_IdAnio__SIS = @FKIdAnio_SIS,
                @FK_IdMesConta__SIS = @FKIdMes_SIS,
                @FK_IdTipoPolizaConta__SIS = @FKIdTipoPoliza_SIS,
                @CT_ModifiedBy = @IdUser,
                @ClavePoliza = @ClavePoliza OUTPUT,
                @Error = @Error OUTPUT;

            IF @ReturnCode <> 0 OR @ClavePoliza IS NULL
            BEGIN
                SET @Error = COALESCE(@Error, N'No se pudo generar la clave de la poliza.');
                GOTO Fail;
            END

            INSERT INTO CONTA.Poliza
            (
                FKIdAnio_SIS,
                FKIdMes_SIS,
                FKIdTipoPoliza_SIS,
                ClavePoliza,
                NombrePoliza,
                FechaPoliza,
                EstaBalanceado,
                Activo,
                FechaCreacion,
                UsuarioCreacion,
                PermitirModificar,
                Autorizado
            )
            VALUES
            (
                @FKIdAnio_SIS,
                @FKIdMes_SIS,
                @FKIdTipoPoliza_SIS,
                @ClavePoliza,
                @NombrePoliza,
                @FechaSolicitud,
                0,
                1,
                SYSDATETIME(),
                @IdUser,
                1,
                0
            );

            SET @PKIdPoliza = CONVERT(INT, SCOPE_IDENTITY());
        END
        ELSE
        BEGIN
            UPDATE CONTA.Poliza
            SET
                NombrePoliza = @NombrePoliza,
                FechaPoliza = @FechaSolicitud,
                FechaModificacion = SYSDATETIME(),
                UsuarioModificacion = @IdUser,
                EstaBalanceado = 0
            WHERE PKIdPoliza = @PKIdPoliza;

            UPDATE pd
            SET
                Activo = 0,
                FechaModificacion = SYSDATETIME(),
                UsuarioModificacion = @IdUser
            FROM CONTA.PolizaDetalle pd
            INNER JOIN @Detalle d
                ON d.PKIdDetalleSolicitudSalida = pd.FKIdReferencia
            WHERE pd.FKIdPoliza_CONTA = @PKIdPoliza
              AND pd.Activo = 1
              AND pd.FKIdTipoDetallePoliza_SIS IN (1, 2);
        END

        INSERT INTO CONTA.PolizaDetalle
        (
            FKIdCuentaContable_CONTA,
            FKIdPoliza_CONTA,
            Descripcion,
            ImporteDebe,
            ImporteHaber,
            FKIdReferencia,
            FKIdTipoDetallePoliza_SIS,
            Activo,
            FechaCreacion,
            UsuarioCreacion
        )
        SELECT
            @CuentaCargo,
            @PKIdPoliza,
            d.Descripcion,
            d.Importe,
            CAST(0 AS DECIMAL(20, 4)),
            d.PKIdDetalleSolicitudSalida,
            1,
            1,
            SYSDATETIME(),
            @IdUser
        FROM @Detalle d
        UNION ALL
        SELECT
            @CuentaAbono,
            @PKIdPoliza,
            d.Descripcion,
            CAST(0 AS DECIMAL(20, 4)),
            d.Importe,
            d.PKIdDetalleSolicitudSalida,
            2,
            1,
            SYSDATETIME(),
            @IdUser
        FROM @Detalle d;

        EXEC @ReturnCode = CONTA.SP_UPDATE_PolizaBalanceada
            @PKIdPoliza = @PKIdPoliza,
            @IdUser = @IdUser,
            @Error = @Error OUTPUT;

        IF @ReturnCode <> 0
        BEGIN
            SET @Error = COALESCE(@Error, N'No se pudo recalcular el balance de la poliza.');
            GOTO Fail;
        END

        UPDATE ALMA.SolicitudSalida
        SET
            FKIdPoliza_CONTA = @PKIdPoliza,
            FechaModificacion = SYSDATETIME(),
            UsuarioModificacion = @IdUser
        WHERE PKIdSolicitudSalida = @PKIdSolicitudSalida;

        DECLARE @ReqGeneral int,@EmpresaGeneral int;
        SELECT @ReqGeneral=MIN(RequisicionId),@EmpresaGeneral=MIN(EmpresaId)
        FROM CONTA.Vw_PolizaOrigenRequisicion WHERE PolizaId=@PKIdPoliza;
        IF @ReqGeneral IS NOT NULL
            EXEC CONTA.SP_UnificarPolizaRequisicion @ReqGeneral,@EmpresaGeneral,@IdUser,@PKIdPoliza OUTPUT;

        IF @StartedTransaction=1 COMMIT TRANSACTION;
        SET @StartedTransaction = 0;

        SET @Error = NULL;
        SET @Mensaje = CONCAT(N'Poliza de salida de almacen generada correctamente. Id: ', @PKIdPoliza);

        SELECT ResultJson =
        (
            SELECT
                N'success' AS Tipo,
                @Mensaje AS Mensaje,
                CONCAT(N'id:', @PKIdPoliza) AS Liga
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );

        RETURN 0;

Fail:
        IF @StartedTransaction=1 AND XACT_STATE()<>0
            ROLLBACK TRANSACTION;
        ELSE IF @StartedTransaction=0 AND XACT_STATE()=1
            ROLLBACK TRANSACTION SalidaAlmacenPolizaSave;

        SELECT ResultJson =
        (
            SELECT
                N'error' AS Tipo,
                @Error AS Mensaje,
                NULL AS Liga
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );

        RETURN 1;
    END TRY
    BEGIN CATCH
        IF @StartedTransaction=1 AND XACT_STATE()<>0
            ROLLBACK TRANSACTION;
        ELSE IF @StartedTransaction=0 AND XACT_STATE()=1
            ROLLBACK TRANSACTION SalidaAlmacenPolizaSave;

        SET @Error = CONCAT(
            N'Error en ALMA.SP_CREATE_PolizaSalidaAlmacen. Linea ',
            ERROR_LINE(),
            N': ',
            ERROR_MESSAGE()
        );

        THROW;
    END CATCH
END
GO
CREATE OR ALTER PROCEDURE ALMA.SP_CREATE_PolizaSalidaPatrimonio
    @PKIdBaja INT,
    @Error NVARCHAR(MAX) = NULL OUTPUT,
    @PKIdPoliza INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE
        @FechaPoliza DATETIME,
        @Anio INT,
        @FKIdAnio_SIS INT,
        @FKIdMes_SIS INT,
        @FKIdTipoPoliza_SIS INT = 1,
        @NombrePoliza NVARCHAR(1000),
        @ClavePoliza NVARCHAR(10),
        @ErrorClave NVARCHAR(MAX),
        @ErrorBalance NVARCHAR(MAX),
        @IdUser INT,
        @Folio NVARCHAR(30),
        @BienClave NVARCHAR(50),
        @BienDescripcion NVARCHAR(1000),
        @Importe DECIMAL(20,4),
        @CuentaCargo INT,
        @CuentaAbono INT,
        @DescripcionDetalle NVARCHAR(600),
        @StartedTran BIT = 0;

    BEGIN TRY
        SET @Error = NULL;
        SET @PKIdPoliza = NULL;

        SELECT
            @FechaPoliza = CONVERT(DATETIME, COALESCE(b.FechaBaja, b.FechaSolicitud, CONVERT(date, GETDATE()))),
            @PKIdPoliza = b.FKIdPoliza_CONTA,
            @IdUser = COALESCE(b.UsuarioModificacion, b.UsuarioCreacion, 1),
            @Folio = b.Folio,
            @BienClave = bn.Clave,
            @BienDescripcion = bn.Descripcion,
            @Importe = COALESCE(bn.ValorActual, bn.Costo, 0)
        FROM ALMA.Bajas b
        INNER JOIN ALMA.Bien bn ON b.FKIdBien_ALMA = bn.PKIdBien
        WHERE b.PKIdBaja = @PKIdBaja
          AND b.Activo = 1;

        IF @FechaPoliza IS NULL
            THROW 54100, N'La baja no existe o esta inactiva.', 1;

        IF ISNULL(@PKIdPoliza, 0) > 0
            RETURN 0;

        IF ISNULL(@Importe, 0) <= 0
            THROW 54101, N'El bien no tiene ValorActual/Costo para generar la poliza de baja.', 1;

        IF OBJECT_ID(N'CONTA.CuentaEspecial', N'U') IS NULL
            THROW 54102, N'No existe CONTA.CuentaEspecial para configurar las cuentas de salida patrimonial.', 1;

        IF COL_LENGTH(N'CONTA.CuentaEspecial', N'FKIdCuentaContable_CONTA') IS NULL
            THROW 54103, N'CONTA.CuentaEspecial debe usar FKIdCuentaContable_CONTA, Activo y campos de control nuevos.', 1;

        SELECT @CuentaCargo = FKIdCuentaContable_CONTA
        FROM CONTA.CuentaEspecial
        WHERE Clave = N'SALIDA_PATRIMONIO_CUENTA_CARGO'
          AND Activo = 1;

        SELECT @CuentaAbono = FKIdCuentaContable_CONTA
        FROM CONTA.CuentaEspecial
        WHERE Clave = N'SALIDA_PATRIMONIO_CUENTA_ABONO'
          AND Activo = 1;

        IF @CuentaCargo IS NULL OR @CuentaAbono IS NULL
            THROW 54104, N'No se han configurado las cuentas de cargo y abono para salida patrimonial.', 1;

        SET @Anio = YEAR(@FechaPoliza);
        SET @FKIdMes_SIS = MONTH(@FechaPoliza);

        SELECT @FKIdAnio_SIS = PKIdAnio
        FROM SIS.Anio
        WHERE Clave = @Anio
          AND Activo = 1;

        IF @FKIdAnio_SIS IS NULL
            THROW 54105, N'No existe el anio contable activo para la fecha de baja.', 1;

        IF @@TRANCOUNT = 0
        BEGIN
            BEGIN TRAN;
            SET @StartedTran = 1;
        END

        EXEC CONTA.SP_CREATE_ClavePoliza
            @FK_IdAnio__SIS = @FKIdAnio_SIS,
            @FK_IdMesConta__SIS = @FKIdMes_SIS,
            @FK_IdTipoPolizaConta__SIS = @FKIdTipoPoliza_SIS,
            @CT_ModifiedBy = @IdUser,
            @ClavePoliza = @ClavePoliza OUTPUT,
            @Error = @ErrorClave OUTPUT;

        IF ISNULL(@ClavePoliza, N'') = N''
            THROW 54106, N'No se pudo generar la clave de poliza para la baja patrimonial.', 1;

        SET @NombrePoliza = CONCAT(N'Baja de bien solicitud: ', @Anio, N' / ', @Folio);

        INSERT INTO CONTA.Poliza (
            FKIdAnio_SIS, FKIdMes_SIS, FKIdTipoPoliza_SIS, ClavePoliza,
            NombrePoliza, FechaPoliza, EstaBalanceado, PermitirModificar,
            FKIdAccionAutorizar_SIS, Autorizado, FechaSolicitud, FechaAutorizacion,
            Activo, FechaCreacion, UsuarioCreacion
        )
        VALUES (
            @FKIdAnio_SIS, @FKIdMes_SIS, @FKIdTipoPoliza_SIS, @ClavePoliza,
            @NombrePoliza, @FechaPoliza, 0, 1,
            NULL, 0, SYSDATETIME(), NULL,
            1, SYSDATETIME(), @IdUser
        );

        SET @PKIdPoliza = CONVERT(INT, SCOPE_IDENTITY());
        SET @DescripcionDetalle = LEFT(CONCAT(N'Baja del bien: ', ISNULL(@BienClave, N''), N' ', ISNULL(@BienDescripcion, N'')), 600);

        INSERT INTO CONTA.PolizaDetalle (
            FKIdCuentaContable_CONTA, FKIdPoliza_CONTA, Descripcion,
            ImporteDebe, ImporteHaber, FKIdReferencia, FKIdTipoDetallePoliza_SIS,
            Activo, FechaCreacion, UsuarioCreacion
        )
        VALUES
            (@CuentaCargo, @PKIdPoliza, @DescripcionDetalle, @Importe, 0, @PKIdBaja, 1, 1, SYSDATETIME(), @IdUser),
            (@CuentaAbono, @PKIdPoliza, @DescripcionDetalle, 0, @Importe, @PKIdBaja, 1, 1, SYSDATETIME(), @IdUser);

        EXEC CONTA.SP_UPDATE_PolizaBalanceada
            @PKIdPoliza = @PKIdPoliza,
            @IdUser = @IdUser,
            @Error = @ErrorBalance OUTPUT;

        IF NULLIF(LTRIM(RTRIM(ISNULL(@ErrorBalance, N''))), N'') IS NOT NULL
            THROW 54107, N'Error al balancear la poliza de baja patrimonial.', 1;

        UPDATE ALMA.Bajas
        SET FKIdPoliza_CONTA = @PKIdPoliza,
            FechaModificacion = SYSDATETIME(),
            UsuarioModificacion = @IdUser
        WHERE PKIdBaja = @PKIdBaja;

        DECLARE @ReqGeneral int,@EmpresaGeneral int;
        SELECT @ReqGeneral=MIN(RequisicionId),@EmpresaGeneral=MIN(EmpresaId)
        FROM CONTA.Vw_PolizaOrigenRequisicion WHERE PolizaId=@PKIdPoliza;
        IF @ReqGeneral IS NOT NULL
            EXEC CONTA.SP_UnificarPolizaRequisicion @ReqGeneral,@EmpresaGeneral,@IdUser,@PKIdPoliza OUTPUT;

        IF @StartedTran = 1 AND XACT_STATE() = 1
            COMMIT;

        RETURN 0;
    END TRY
    BEGIN CATCH
        IF @StartedTran = 1 AND @@TRANCOUNT > 0
            ROLLBACK;

        SET @Error = CONCAT(N'Error al generar poliza de baja patrimonial: ', ERROR_MESSAGE(), N' Linea: ', ERROR_LINE());
        SET @PKIdPoliza = NULL;
        RETURN 1;
    END CATCH
END;
GO
CREATE OR ALTER PROCEDURE PRES.SP_RegresarChequeASolicitudSuficiencia
    @PKIdCheque INT,
    @FKIdEmpresa_SIS INT,
    @Motivo NVARCHAR(1000),
    @IdUser INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;

    SET @Motivo = LTRIM(RTRIM(COALESCE(@Motivo, N'')));

    IF @PKIdCheque <= 0 OR @FKIdEmpresa_SIS <= 0 OR @IdUser <= 0
        THROW 51000, N'No fue posible identificar el cheque, la empresa o el usuario activo.', 1;

    IF LEN(@Motivo) < 10
        THROW 51001, N'Capture un motivo de al menos 10 caracteres para regresar el cheque.', 1;

    DECLARE
        @PKIdCLC INT,
        @PKIdContrato INT,
        @PKIdAutorizacion INT,
        @PKIdSolicitud INT,
        @PKIdRequisicion INT,
        @PKIdOrdenCompra INT,
        @PKIdCotizacion INT,
        @PKIdRegreso INT,
        @PolizasGeneradas INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @PKIdRegreso = R.PKIdRegresoChequeSuficiencia,
               @PKIdSolicitud = R.FKIdSolicitudSuficiencia_PRES,
               @PKIdRequisicion = R.FKIdRequisicion_ORCO
        FROM PRES.RegresoChequeSuficiencia R WITH (UPDLOCK, HOLDLOCK)
        WHERE R.FKIdCheque_PRES = @PKIdCheque
          AND R.FKIdEmpresa_SIS = @FKIdEmpresa_SIS;

        IF @PKIdRegreso IS NOT NULL
        BEGIN
            SELECT @PolizasGeneradas = COUNT(*)
            FROM PRES.RegresoChequeSuficienciaPoliza
            WHERE FKIdRegresoChequeSuficiencia_PRES = @PKIdRegreso
              AND Activo = 1;

            COMMIT TRANSACTION;

            SELECT @PKIdRegreso AS PKIdRegresoChequeSuficiencia,
                   @PKIdSolicitud AS PKIdSolicitudSuficiencia,
                   @PKIdRequisicion AS PKIdRequisicion,
                   @PolizasGeneradas AS PolizasGeneradas,
                   CAST(1 AS BIT) AS YaProcesado;
            RETURN;
        END;

        SELECT @PKIdCLC = C.FKIdCLC_PRES
        FROM PRES.Cheque C WITH (UPDLOCK, HOLDLOCK)
        WHERE C.PKIdCheque = @PKIdCheque
          AND C.FKIdEmpresa_SIS = @FKIdEmpresa_SIS
          AND C.Activo = 1
          AND (C.Estatus>=2 OR EXISTS(
            SELECT 1 FROM CONTA.PolizaEtapa E
            CROSS APPLY OPENJSON(E.DocumentosJson) WITH(Documento nvarchar(40),DocumentoId int) J
            WHERE E.FKIdPoliza_CONTA=C.FKIdPoliza_CONTA AND E.Autorizado=1 AND E.EsReversa=0
              AND J.Documento='Cheque' AND J.DocumentoId=C.PKIdCheque));

        IF @PKIdCLC IS NULL
            THROW 51002, N'El cheque no existe, no pertenece a la empresa activa o todavÃ­a no estÃ¡ autorizado.', 1;

        SELECT @PKIdContrato = C.FKIdContrato_PRES
        FROM PRES.CLC C WITH (UPDLOCK, HOLDLOCK)
        WHERE C.PKIdCLC = @PKIdCLC
          AND C.FKIdEmpresa_SIS = @FKIdEmpresa_SIS
          AND C.Activo = 1;

        SELECT @PKIdAutorizacion = C.FKIdAutorizacionSuficiencia_PRES
        FROM PRES.Contrato C WITH (UPDLOCK, HOLDLOCK)
        WHERE C.PKIdContrato = @PKIdContrato
          AND C.FKIdEmpresa_SIS = @FKIdEmpresa_SIS
          AND C.Activo = 1;

        SELECT @PKIdSolicitud = A.FKIdSolicitudSuficiencia_PRES
        FROM PRES.AutorizacionSuficiencia A WITH (UPDLOCK, HOLDLOCK)
        WHERE A.PKIdAutorizacionSuficiencia = @PKIdAutorizacion
          AND A.FKIdEmpresa_SIS = @FKIdEmpresa_SIS
          AND A.Activo = 1;

        IF @PKIdContrato IS NULL OR @PKIdAutorizacion IS NULL OR @PKIdSolicitud IS NULL
            THROW 51003, N'La cadena cheque, CLC, contrato, autorizaciÃ³n y solicitud estÃ¡ incompleta o ya fue modificada.', 1;

        IF NOT EXISTS
        (
            SELECT 1
            FROM PRES.SolicitudSuficiencia S WITH (UPDLOCK, HOLDLOCK)
            WHERE S.PKIdSolicitudSuficiencia = @PKIdSolicitud
              AND S.FKIdEmpresa_SIS = @FKIdEmpresa_SIS
              AND S.Activo = 1
        )
            THROW 51004, N'La solicitud de suficiencia de origen ya no estÃ¡ activa.', 1;

        SELECT @PKIdRequisicion = S.FKIdRequisicion_ORCO
        FROM PRES.SolicitudSuficiencia S WITH (UPDLOCK, HOLDLOCK)
        WHERE S.PKIdSolicitudSuficiencia = @PKIdSolicitud
          AND S.FKIdEmpresa_SIS = @FKIdEmpresa_SIS
          AND S.Activo = 1;

        IF @PKIdRequisicion IS NULL OR NOT EXISTS
        (
            SELECT 1 FROM ORCO.Requisicion R WITH (UPDLOCK, HOLDLOCK)
            WHERE R.PKIdRequisicion = @PKIdRequisicion
              AND R.FKIdEmpresa_SIS = @FKIdEmpresa_SIS AND R.Activo = 1
        )
            THROW 51013, N'La requisicion de origen ya no esta activa o no pertenece a la empresa actual.', 1;

        SELECT @PKIdOrdenCompra = MIN(O.PKIdOrdenCompra)
        FROM ORCO.OrdenCompra O WITH (UPDLOCK, HOLDLOCK)
        WHERE O.FKIdRequisicion_ORCO = @PKIdRequisicion
          AND O.FKIdEmpresa_SIS = @FKIdEmpresa_SIS AND O.Activo = 1;

        IF (SELECT COUNT(*) FROM ORCO.OrdenCompra O WITH (UPDLOCK, HOLDLOCK)
            WHERE O.FKIdRequisicion_ORCO = @PKIdRequisicion
              AND O.FKIdEmpresa_SIS = @FKIdEmpresa_SIS AND O.Activo = 1) > 1
            THROW 51014, N'La requisicion tiene mas de una orden activa. Resuelva las ramas adicionales antes de regresar el cheque.', 1;

        SELECT @PKIdCotizacion = O.FKIdCotizacion_ORCO
        FROM ORCO.OrdenCompra O WHERE O.PKIdOrdenCompra = @PKIdOrdenCompra;

        IF EXISTS
        (
            SELECT 1
            FROM ALMA.Almacen A WITH (UPDLOCK, HOLDLOCK)
            INNER JOIN ORCO.OrdenCompraDetalle OD
                ON OD.PKIdOrdenCompraDetalle = A.FKIdDetalleOrdenCompra_ORCO
            WHERE OD.FKIdOrdenCompra_ORCO = @PKIdOrdenCompra AND A.Activo = 1
              AND (A.InventarioCerrado = 1 OR A.EsContabilizado = 1
                   OR EXISTS (SELECT 1 FROM ALMA.DetalleSolicitudSalida DS
                              WHERE DS.FKIdAlmacen_ALMA = A.PKIdAlmacen AND DS.Activo = 1))
        )
            THROW 51015, N'La orden tiene entradas cerradas, contabilizadas o con salidas. Primero tramite su devolucion en Almacen.', 1;

        IF EXISTS
        (
            SELECT 1 FROM PRES.Cheque WITH (UPDLOCK, HOLDLOCK)
            WHERE FKIdCLC_PRES = @PKIdCLC AND Activo = 1 AND PKIdCheque <> @PKIdCheque
        )
            THROW 51005, N'La CLC tiene otro cheque activo. No es seguro regresar toda la cadena desde este cheque.', 1;

        IF EXISTS
        (
            SELECT 1 FROM PRES.CLC WITH (UPDLOCK, HOLDLOCK)
            WHERE FKIdContrato_PRES = @PKIdContrato AND Activo = 1 AND PKIdCLC <> @PKIdCLC
        )
            THROW 51006, N'El contrato tiene otra CLC activa. Debe resolver esa rama antes de regresar a suficiencia.', 1;

        IF EXISTS
        (
            SELECT 1 FROM PRES.Contrato WITH (UPDLOCK, HOLDLOCK)
            WHERE FKIdAutorizacionSuficiencia_PRES = @PKIdAutorizacion
              AND Activo = 1 AND PKIdContrato <> @PKIdContrato
        )
            THROW 51007, N'La autorizaciÃ³n tiene otro contrato activo. No se puede cancelar una rama compartida.', 1;

        IF EXISTS
        (
            SELECT 1 FROM PRES.AutorizacionSuficiencia WITH (UPDLOCK, HOLDLOCK)
            WHERE FKIdSolicitudSuficiencia_PRES = @PKIdSolicitud
              AND Activo = 1 AND PKIdAutorizacionSuficiencia <> @PKIdAutorizacion
        )
            THROW 51008, N'La solicitud tiene otra autorizaciÃ³n activa. No se puede regresar una rama compartida.', 1;

        DECLARE @Facturas TABLE
        (
            PKIdFactura INT NOT NULL PRIMARY KEY,
            FKIdPoliza_CONTA INT NOT NULL
        );

        INSERT INTO @Facturas (PKIdFactura, FKIdPoliza_CONTA)
        SELECT F.PKIdFactura, F.FKIdPoliza_CONTA
        FROM PRES.Factura F WITH (UPDLOCK, HOLDLOCK)
        WHERE F.FKIdContrato_PRES = @PKIdContrato
          AND F.FKIdEmpresa_SIS = @FKIdEmpresa_SIS
          AND F.Activo = 1;

        DECLARE @EtapasPoliza TABLE
        (
            FKIdPoliza_CONTA INT NOT NULL,
            Etapa NVARCHAR(50) NOT NULL
        );

        INSERT INTO @EtapasPoliza (FKIdPoliza_CONTA, Etapa)
        SELECT FKIdPoliza_CONTA, N'Cheque'
        FROM PRES.Cheque WHERE PKIdCheque = @PKIdCheque
        UNION ALL
        SELECT FKIdPoliza_CONTA, N'CLC'
        FROM PRES.CLC WHERE PKIdCLC = @PKIdCLC
        UNION ALL
        SELECT FKIdPoliza_CONTA, N'Contrato'
        FROM PRES.Contrato WHERE PKIdContrato = @PKIdContrato AND FKIdPoliza_CONTA IS NOT NULL
        UNION ALL
        SELECT FKIdPoliza_CONTA, N'Factura'
        FROM @Facturas
        UNION ALL
        SELECT FKIdPoliza_CONTA, N'Orden de compra'
        FROM ORCO.OrdenCompra
        WHERE PKIdOrdenCompra = @PKIdOrdenCompra AND FKIdPoliza_CONTA IS NOT NULL;

        INSERT INTO @EtapasPoliza (FKIdPoliza_CONTA, Etapa)
        SELECT FKIdPolizaLiberacion_CONTA, N'Liberacion de remanente'
        FROM PRES.Contrato
        WHERE PKIdContrato = @PKIdContrato AND FKIdPolizaLiberacion_CONTA IS NOT NULL;

        DECLARE @Polizas TABLE
        (
            FKIdPolizaOriginal_CONTA INT NOT NULL PRIMARY KEY,
            Etapas NVARCHAR(250) NOT NULL
        );

        -- Seleccionar lotes pendientes, no la cabecera general completa.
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

        INSERT INTO PRES.RegresoChequeSuficiencia
        (
            FKIdEmpresa_SIS,
            FKIdCheque_PRES,
            FKIdSolicitudSuficiencia_PRES,
            FKIdRequisicion_ORCO,
            FKIdOrdenCompra_ORCO,
            FKIdCotizacion_ORCO,
            Motivo,
            UsuarioCreacion
        )
        VALUES
        (
            @FKIdEmpresa_SIS,
            @PKIdCheque,
            @PKIdSolicitud,
            @PKIdRequisicion,
            @PKIdOrdenCompra,
            @PKIdCotizacion,
            @Motivo,
            @IdUser
        );

        SET @PKIdRegreso = SCOPE_IDENTITY();

        DECLARE
            @PKIdPolizaOriginal INT,
            @PKIdPolizaReversion INT,
            @PolizaGeneralOrigen int,@EtapaOriginalId int,@EtapaAutorizada bit,
            @FKIdAnio INT,
            @FKIdMes INT,
            @FKIdTipoPoliza INT,
            @FechaPoliza DATETIME,
            @ClaveOriginal NVARCHAR(20),
            @ClaveReversion NVARCHAR(20),
            @NombreReversion NVARCHAR(2000),
            @Etapas NVARCHAR(250),
            @Error NVARCHAR(MAX),
            @ResultadoClave INT;

        DECLARE PolizasCursor CURSOR LOCAL FAST_FORWARD FOR
            SELECT X.FKIdPolizaOriginal_CONTA, X.Etapas
            FROM @Polizas X
            ORDER BY X.FKIdPolizaOriginal_CONTA;

        OPEN PolizasCursor;
        FETCH NEXT FROM PolizasCursor INTO @PKIdPolizaOriginal, @Etapas;

        WHILE @@FETCH_STATUS = 0
        BEGIN
            SELECT @FKIdTipoPoliza=E.FKIdTipoPoliza_SIS,@ClaveOriginal=E.ClaveOrigen,
                   @PolizaGeneralOrigen=E.FKIdPoliza_CONTA,@EtapaOriginalId=E.PKIdPolizaEtapa,@EtapaAutorizada=E.Autorizado
            FROM CONTA.PolizaEtapa E WHERE E.PolizaOrigenId=@PKIdPolizaOriginal;
            SET @FechaPoliza=CONVERT(date,GETDATE());
            SET @FKIdMes=MONTH(@FechaPoliza);
            SET @FKIdAnio=NULL;
            SELECT @FKIdAnio=PKIdAnio FROM SIS.Anio WHERE Clave=YEAR(@FechaPoliza) AND Activo=1;
            IF @FKIdAnio IS NULL THROW 51012,'No existe un ejercicio activo para la fecha de la reversa.',1;

            SET @ClaveReversion = NULL;
            SET @Error = NULL;

            EXEC @ResultadoClave = CONTA.SP_CREATE_ClavePoliza
                @FK_IdAnio__SIS = @FKIdAnio,
                @FK_IdMesConta__SIS = @FKIdMes,
                @FK_IdTipoPolizaConta__SIS = @FKIdTipoPoliza,
                @CT_ModifiedBy = @IdUser,
                @ClavePoliza = @ClaveReversion OUTPUT,
                @Error = @Error OUTPUT;

            IF @ResultadoClave <> 0 OR NULLIF(@ClaveReversion, N'') IS NULL
            BEGIN
                SET @Error = LEFT(COALESCE(NULLIF(@Error, N''), N'No se pudo generar la clave de la pÃ³liza de reversiÃ³n.'), 2048);
                THROW 51012, @Error, 1;
            END;

            SET @NombreReversion = LEFT(
                CONCAT(N'ReversiÃ³n ', @ClaveOriginal, N' por regreso de cheque ', @PKIdCheque,
                       N' a solicitud de suficiencia. Etapas: ', @Etapas),
                2000);

            INSERT INTO CONTA.Poliza
            (
                FKIdAnio_SIS,
                FKIdMes_SIS,
                FKIdTipoPoliza_SIS,
                ClavePoliza,
                NombrePoliza,
                FechaPoliza,
                EstaBalanceado,
                Activo,
                FechaCreacion,
                UsuarioCreacion,
                PermitirModificar,
                Autorizado,
                FechaSolicitud,
                FechaAutorizacion
            )
            VALUES
            (
                @FKIdAnio,
                @FKIdMes,
                @FKIdTipoPoliza,
                @ClaveReversion,
                @NombreReversion,
                @FechaPoliza,
                1,
                1,
                SYSDATETIME(),
                @IdUser,
                0,
                @EtapaAutorizada,
                SYSDATETIME(),
                CASE WHEN @EtapaAutorizada=1 THEN SYSDATETIME() ELSE NULL END
            );

            SET @PKIdPolizaReversion = SCOPE_IDENTITY();

            INSERT INTO CONTA.PolizaDetalle
            (
                FKIdCuentaContable_CONTA,
                FKIdPoliza_CONTA,
                Descripcion,
                ImporteDebe,
                ImporteHaber,
                FKIdReferencia,
                FKIdDetalleOriginal_CONTA,
                FKIdTipoDetallePoliza_SIS,
                Activo,
                FechaCreacion,
                UsuarioCreacion
            )
            SELECT D.FKIdCuentaContable_CONTA,
                   @PKIdPolizaReversion,
                   LEFT(CONCAT(N'ReversiÃ³n: ', COALESCE(D.Descripcion, N'')), 1200),
                   COALESCE(D.ImporteHaber, 0),
                   COALESCE(D.ImporteDebe, 0),
                   @PKIdCheque,
                   D.PKIdPolizaDetalle,
                   CASE D.FKIdTipoDetallePoliza_SIS
                       WHEN 1 THEN 2
                       WHEN 2 THEN 1
                       WHEN 3 THEN 4
                       WHEN 4 THEN 3
                       ELSE D.FKIdTipoDetallePoliza_SIS
                   END,
                   1,
                   SYSDATETIME(),
                   @IdUser
            FROM CONTA.PolizaDetalle D
            WHERE EXISTS(SELECT 1 FROM CONTA.PolizaMovimientoEtapa M JOIN CONTA.PolizaEtapa E ON E.PKIdPolizaEtapa=M.FKIdPolizaEtapa_CONTA
                WHERE M.FKIdPolizaDetalle_CONTA=D.PKIdPolizaDetalle AND E.PolizaOrigenId=@PKIdPolizaOriginal) AND D.Activo=1
              AND D.FKIdDetalleOriginal_CONTA IS NULL
              AND NOT EXISTS(SELECT 1 FROM CONTA.PolizaDetalle R WHERE R.FKIdDetalleOriginal_CONTA=D.PKIdPolizaDetalle AND R.Activo=1);

            INSERT INTO PRES.RegresoChequeSuficienciaPoliza
            (
                FKIdRegresoChequeSuficiencia_PRES,
                FKIdPolizaOriginal_CONTA,
                FKIdPolizaReversion_CONTA,
                FKIdEtapaOriginal_CONTA,
                Etapas,
                UsuarioCreacion
            )
            VALUES
            (
                @PKIdRegreso,
                @PolizaGeneralOrigen,
                @PKIdPolizaReversion,
                @EtapaOriginalId,
                @Etapas,
                @IdUser
            );

            SET @PolizasGeneradas += 1;
            FETCH NEXT FROM PolizasCursor INTO @PKIdPolizaOriginal, @Etapas;
        END;

        CLOSE PolizasCursor;
        DEALLOCATE PolizasCursor;

        UPDATE PRES.ChequePartidas
        SET Activo = 0, FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE FKIdCheque_PRES = @PKIdCheque AND Activo = 1;

        UPDATE PRES.Cheque
        SET Estatus = 4,
            Activo = 0,
            Observaciones = LEFT(CONCAT(COALESCE(Observaciones + N' | ', N''),
                N'Regresado a solicitud de suficiencia. Motivo: ', @Motivo), 1000),
            FechaModificacion = SYSDATETIME(),
            UsuarioModificacion = @IdUser
        WHERE PKIdCheque = @PKIdCheque AND Activo = 1;

        UPDATE PRES.CLCFactura
        SET Activo = 0, FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE Activo = 1
          AND
          (
              FKIdCLC_PRES = @PKIdCLC
              OR EXISTS
                 (
                     SELECT 1 FROM @Facturas F
                     WHERE F.PKIdFactura = PRES.CLCFactura.FKIdFactura_PRES
                 )
          );

        UPDATE PRES.CLCDetalle
        SET Activo = 0, FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE FKIdCLC_PRES = @PKIdCLC AND Activo = 1;

        UPDATE PRES.CLC
        SET Estatus = 4,
            Activo = 0,
            Observaciones = LEFT(CONCAT(COALESCE(Observaciones + N' | ', N''),
                N'Regresada a solicitud de suficiencia. Motivo: ', @Motivo), 1000),
            FechaModificacion = SYSDATETIME(),
            UsuarioModificacion = @IdUser
        WHERE PKIdCLC = @PKIdCLC AND Activo = 1;

        UPDATE D
        SET D.Activo = 0, D.FechaModificacion = SYSDATETIME(), D.UsuarioModificacion = @IdUser
        FROM PRES.FacturaDetalle D
        INNER JOIN @Facturas F ON F.PKIdFactura = D.FKIdFactura_PRES
        WHERE D.Activo = 1;

        UPDATE F
        SET F.Estatus = 4,
            F.Activo = 0,
            F.Observaciones = CONCAT(COALESCE(F.Observaciones + N' | ', N''),
                N'Regresada a solicitud de suficiencia. Motivo: ', @Motivo),
            F.FechaModificacion = SYSDATETIME(),
            F.UsuarioModificacion = @IdUser
        FROM PRES.Factura F
        INNER JOIN @Facturas T ON T.PKIdFactura = F.PKIdFactura
        WHERE F.Activo = 1;

        EXEC sys.sp_set_session_context @key = N'EG_ALLOW_CONTRACT_REVERSAL', @value = 1;

        UPDATE PRES.ContratoDetalle
        SET Activo = 0, FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE FKIdContrato_PRES = @PKIdContrato AND Activo = 1;

        UPDATE PRES.Contrato
        SET Estatus = 4,
            Activo = 0,
            Observaciones = CONCAT(COALESCE(Observaciones + N' | ', N''),
                N'Regresado a solicitud de suficiencia. Motivo: ', @Motivo),
            FechaModificacion = SYSDATETIME(),
            UsuarioModificacion = @IdUser
        WHERE PKIdContrato = @PKIdContrato AND Activo = 1;

        EXEC sys.sp_set_session_context @key = N'EG_ALLOW_CONTRACT_REVERSAL', @value = NULL;

        UPDATE PRES.AutorizacionSuficienciaDetalle
        SET Activo = 0, FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE FKIdAutorizacionSuficiencia_PRES = @PKIdAutorizacion AND Activo = 1;

        UPDATE PRES.AutorizacionSuficiencia
        SET Estatus = 3,
            Activo = 0,
            Observaciones = LEFT(CONCAT(COALESCE(Observaciones + N' | ', N''),
                N'Regresada desde cheque. Motivo: ', @Motivo), 1000),
            FechaModificacion = SYSDATETIME(),
            UsuarioModificacion = @IdUser
        WHERE PKIdAutorizacionSuficiencia = @PKIdAutorizacion AND Activo = 1;

        UPDATE PRES.SolicitudSuficiencia
        SET Estatus = 1,
            Activo = 0,
            Justificacion = LEFT(CONCAT(COALESCE(Justificacion + N' | ', N''),
                N'Regresada desde cheque para correcciÃ³n. Motivo: ', @Motivo), 2000),
            FechaModificacion = SYSDATETIME(),
            UsuarioModificacion = @IdUser
        WHERE PKIdSolicitudSuficiencia = @PKIdSolicitud;

        UPDATE PRES.SolicitudSuficienciaDetalle
        SET Activo = 0, FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE FKIdSolicitudSuficiencia_PRES = @PKIdSolicitud AND Activo = 1;

        -- Entradas abiertas: se anulan; las cerradas, contabilizadas o consumidas
        -- fueron bloqueadas antes para exigir una devolucion formal.
        UPDATE A
        SET A.Activo = 0, A.FechaModificacion = SYSDATETIME(), A.UsuarioModificacion = @IdUser
        FROM ALMA.Almacen A
        INNER JOIN ORCO.OrdenCompraDetalle OD
            ON OD.PKIdOrdenCompraDetalle = A.FKIdDetalleOrdenCompra_ORCO
        WHERE OD.FKIdOrdenCompra_ORCO = @PKIdOrdenCompra AND A.Activo = 1;

        UPDATE ORCO.OrdenCompraDetalle
        SET CantidadRecibida = 0, Activo = 0,
            FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE FKIdOrdenCompra_ORCO = @PKIdOrdenCompra AND Activo = 1;

        UPDATE ORCO.OrdenCompraPartida
        SET Activo = 0, FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE FKIdOrdenCompra_ORCO = @PKIdOrdenCompra AND Activo = 1;

        UPDATE ORCO.Contratos
        SET Activo = 0, FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE FKIdOrdenCompra_ORCO = @PKIdOrdenCompra AND Activo = 1;

        EXEC sys.sp_set_session_context @key = N'EG_ALLOW_ORDER_REVERSAL', @value = 1;

        UPDATE ORCO.OrdenCompra
        SET Activo = 0,
            FechaCancelacion = CONVERT(date, SYSDATETIME()),
            MotivoCancelacion = LEFT(@Motivo, 1000),
            Observaciones = LEFT(CONCAT(COALESCE(Observaciones + N' | ', N''),
                N'Regresada hasta requisicion desde cheque ', @PKIdCheque, N'.'), 2000),
            FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE PKIdOrdenCompra = @PKIdOrdenCompra AND Activo = 1;

        EXEC sys.sp_set_session_context @key = N'EG_ALLOW_ORDER_REVERSAL', @value = NULL;

        UPDATE CD
        SET CD.Activo = 0, CD.FechaModificacion = SYSDATETIME(), CD.UsuarioModificacion = @IdUser
        FROM ORCO.CotizacionDetalle CD
        INNER JOIN ORCO.Cotizacion C ON C.PKIdCotizacion = CD.FKIdCotizacion_ORCO
        WHERE C.FKIdRequisicion_ORCO = @PKIdRequisicion AND CD.Activo = 1;

        UPDATE ORCO.Cotizacion
        SET Activo = 0, FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE FKIdRequisicion_ORCO = @PKIdRequisicion AND Activo = 1;

        -- REVERSA_BIENES_PATRIMONIALES: conservar el bien y su vinculo historico con la compra.
        IF EXISTS (
            SELECT 1 FROM ALMA.Bien B WITH (UPDLOCK, HOLDLOCK)
            JOIN ORCO.OrdenCompraDetalle D ON D.PKIdOrdenCompraDetalle = B.FKIdDetalleOrdenCompra_ORCO
            WHERE D.FKIdOrdenCompra_ORCO = @PKIdOrdenCompra AND B.Activo = 1
              AND (B.FKIdEmpresa_SIS <> @FKIdEmpresa_SIS OR B.EstaResguardado = 1
                   OR EXISTS (SELECT 1 FROM ALMA.ResguardoDetalle R WHERE R.FKIdBien_ALMA=B.PKIdBien AND R.Activo=1)
                   OR EXISTS (SELECT 1 FROM ALMA.Bajas X WHERE X.FKIdBien_ALMA=B.PKIdBien AND X.Activo=1)))
            THROW 51016, 'Libere los resguardos y resuelva las bajas antes de revertir los bienes de la compra.', 1;

        UPDATE B SET Activo=0, FechaModificacion=SYSDATETIME(), UsuarioModificacion=@IdUser
        FROM ALMA.Bien B
        JOIN ORCO.OrdenCompraDetalle D ON D.PKIdOrdenCompraDetalle=B.FKIdDetalleOrdenCompra_ORCO
        WHERE D.FKIdOrdenCompra_ORCO=@PKIdOrdenCompra AND B.FKIdEmpresa_SIS=@FKIdEmpresa_SIS AND B.Activo=1;

        UPDATE ORCO.Requisicion
        SET Activo = 1,
            Observaciones = LEFT(CONCAT(COALESCE(Observaciones + N' | ', N''),
                N'Expediente reabierto desde cheque ', @PKIdCheque, N'. Motivo: ', @Motivo), 2000),
            FechaModificacion = SYSDATETIME(), UsuarioModificacion = @IdUser
        WHERE PKIdRequisicion = @PKIdRequisicion;

        DECLARE @PolizaGeneral int;
        EXEC CONTA.SP_UnificarPolizaRequisicion @PKIdRequisicion,@FKIdEmpresa_SIS,@IdUser,@PolizaGeneral OUTPUT;

        COMMIT TRANSACTION;

        SELECT @PKIdRegreso AS PKIdRegresoChequeSuficiencia,
               @PKIdSolicitud AS PKIdSolicitudSuficiencia,
               @PKIdRequisicion AS PKIdRequisicion,
               @PolizasGeneradas AS PolizasGeneradas,
               CAST(0 AS BIT) AS YaProcesado;
    END TRY
    BEGIN CATCH
        EXEC sys.sp_set_session_context @key = N'EG_ALLOW_ORDER_REVERSAL', @value = NULL;
        IF CURSOR_STATUS('local', 'PolizasCursor') >= 0
            CLOSE PolizasCursor;
        IF CURSOR_STATUS('local', 'PolizasCursor') >= -1
            DEALLOCATE PolizasCursor;

        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;

        THROW;
    END CATCH;
END;
GO
