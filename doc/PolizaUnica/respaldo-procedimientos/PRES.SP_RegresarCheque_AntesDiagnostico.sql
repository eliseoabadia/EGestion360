CREATE   PROCEDURE PRES.SP_RegresarChequeASolicitudSuficiencia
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

