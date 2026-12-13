CREATE   PROCEDURE [CONTA].[SP_SaldoMensual]
AS
BEGIN
    SET NOCOUNT ON;
    SET LANGUAGE Spanish;

    DECLARE @v_FK_IdMesAnterior INT;
    DECLARE @v_FK_IdMesActual INT;
    DECLARE @v_FK_IdAnioAnterior INT;
    DECLARE @v_FK_IdAnioActual INT;
    DECLARE @v_FK_IdMesSiguiente INT;
    DECLARE @v_FK_IdAnioSiguiente INT;
    DECLARE @v_mesesActuales INT;
    DECLARE @tipo NVARCHAR(100);
    DECLARE @message NVARCHAR(4000);

    SELECT @v_mesesActuales = COUNT(cmab.Actual)
    FROM [CONTA].[MesActual] AS cmab
    WHERE cmab.Actual = 1;

    IF @v_mesesActuales <> 1
    BEGIN
        SET @message = CONCAT('ERROR: Verifique el anio y mes actual que pretende cerrar, Verifique la tabla ', 'CONTA.MesActual');
        SELECT CAST(JSON_QUERY(CONCAT('{', '"tipo":"ERROR"', ',', '"mensaje":"', @message, '"', ',', '"liga":""', '}')) AS NVARCHAR(4000)) AS ResultJson;
        RETURN;
    END;

    SELECT
        @v_FK_IdAnioActual = cmab.FKIdAnio_SIS,
        @v_FK_IdMesActual = cmab.FKIdMes_SIS
    FROM [CONTA].[MesActual] AS cmab
    WHERE cmab.Actual = 1;

    IF @v_FK_IdAnioActual IS NULL OR @v_FK_IdMesActual IS NULL
    BEGIN
        SET @message = CONCAT('ERROR: Verifique el anio y mes actual que pretende cerrar, Verifique la tabla ', 'CONTA.MesActual');
        SELECT CAST(JSON_QUERY(CONCAT('{', '"tipo":"ERROR"', ',', '"mensaje":"', @message, '"', ',', '"liga":""', '}')) AS NVARCHAR(4000)) AS ResultJson;
        RETURN;
    END;

    SET @v_FK_IdMesSiguiente = CASE WHEN @v_FK_IdMesActual + 1 > 13 THEN 1 ELSE @v_FK_IdMesActual + 1 END;
    SET @v_FK_IdAnioSiguiente = CASE WHEN @v_FK_IdMesActual + 1 > 13 THEN @v_FK_IdAnioActual + 1 ELSE @v_FK_IdAnioActual END;
    SET @v_FK_IdMesAnterior = CASE WHEN @v_FK_IdMesActual = 1 THEN 13 ELSE @v_FK_IdMesActual - 1 END;
    SET @v_FK_IdAnioAnterior = CASE WHEN @v_FK_IdMesActual = 1 THEN @v_FK_IdAnioActual - 1 ELSE @v_FK_IdAnioActual END;

    DECLARE @tmp_SaldoMensual TABLE
    (
        FKIdAnio_SIS INT,
        FKIdMes_SIS INT,
        FKIdCuentaContable INT,
        FKIdTipoCuenta_CONTA INT,
        SaldoInicial DECIMAL(38, 2),
        Cargos DECIMAL(38, 2),
        Abonos DECIMAL(38, 2),
        SaldoFinal DECIMAL(38, 2),
        FechaCreacion DATETIME2(6)
    );

    INSERT INTO @tmp_SaldoMensual
    (
        FKIdAnio_SIS,
        FKIdMes_SIS,
        FKIdCuentaContable,
        FKIdTipoCuenta_CONTA,
        SaldoInicial,
        Cargos,
        Abonos,
        SaldoFinal,
        FechaCreacion
    )
    SELECT
        @v_FK_IdAnioActual AS FKIdAnio_SIS,
        @v_FK_IdMesActual AS FKIdMes_SIS,
        cb.FKIdCuentaContable,
        scc2.FKIdTipoCuenta_CONTA,
        ISNULL(cb.SaldoFinal, 0) AS SaldoInicial,
        0 AS Cargos,
        0 AS Abonos,
        0 AS SaldoFinal,
        SYSDATETIME()
    FROM [CONTA].[SaldoMensual] AS cb
    INNER JOIN [CONTA].[CuentaContable] AS scc2 ON cb.FKIdCuentaContable = scc2.PKIdCuentaContable
    WHERE cb.FKIdAnio_SIS = @v_FK_IdAnioAnterior
      AND cb.FKIdMes_SIS = @v_FK_IdMesAnterior
      AND scc2.IsCuentaDetalle = 1
      AND cb.Activo = 1
      AND scc2.Activo = 1
    UNION ALL
    SELECT
        @v_FK_IdAnioActual AS FKIdAnio_SIS,
        @v_FK_IdMesActual AS FKIdMes_SIS,
        cdp.FKIdCuentaContable_CONTA,
        scc.FKIdTipoCuenta_CONTA,
        0 AS SaldoInicial,
        SUM(cdp.ImporteDebe) AS Cargos,
        SUM(cdp.ImporteHaber) AS Abonos,
        0 AS SaldoFinal,
        SYSDATETIME()
    FROM [CONTA].[Poliza] AS cp
    INNER JOIN [CONTA].[PolizaDetalle] AS cdp ON cdp.FKIdPoliza_CONTA = cp.PKIdPoliza
    INNER JOIN [CONTA].[CuentaContable] AS scc ON cdp.FKIdCuentaContable_CONTA = scc.PKIdCuentaContable
    WHERE cp.FKIdAnio_SIS = @v_FK_IdAnioActual
      AND cp.FKIdMes_SIS = @v_FK_IdMesActual
      AND scc.IsCuentaDetalle = 1
      AND cp.Activo = 1
      AND cdp.Activo = 1
    GROUP BY scc.FKIdTipoCuenta_CONTA, cdp.FKIdCuentaContable_CONTA;

    DELETE FROM [CONTA].[SaldoMensual]
    WHERE FKIdAnio_SIS = @v_FK_IdAnioActual
      AND FKIdMes_SIS = @v_FK_IdMesActual;

    INSERT INTO [CONTA].[SaldoMensual]
    (
        FKIdAnio_SIS,
        FKIdMes_SIS,
        FKIdCuentaContable,
        SaldoInicial,
        Cargos,
        Abonos,
        SaldoFinal,
        FechaCreacion
    )
    SELECT
        cb.FKIdAnio_SIS,
        cb.FKIdMes_SIS,
        cb.FKIdCuentaContable,
        ISNULL(SUM(cb.SaldoInicial), 0) AS SaldoInicial,
        ISNULL(SUM(cb.Cargos), 0) AS Cargos,
        ISNULL(SUM(cb.Abonos), 0) AS Abonos,
        CASE
            WHEN cb.FKIdTipoCuenta_CONTA = 1 THEN ISNULL(SUM(cb.SaldoInicial), 0) - ISNULL(SUM(cb.Cargos), 0) + ISNULL(SUM(cb.Abonos), 0)
            WHEN cb.FKIdTipoCuenta_CONTA = 2 THEN ISNULL(SUM(cb.SaldoInicial), 0) + ISNULL(SUM(cb.Cargos), 0) - ISNULL(SUM(cb.Abonos), 0)
            ELSE ISNULL(SUM(cb.SaldoInicial), 0) + ISNULL(SUM(cb.Cargos), 0) - ISNULL(SUM(cb.Abonos), 0)
        END AS SaldoFinal,
        MAX(cb.FechaCreacion) AS FechaCreacion
    FROM @tmp_SaldoMensual AS cb
    WHERE cb.FKIdAnio_SIS = @v_FK_IdAnioActual
      AND cb.FKIdMes_SIS = @v_FK_IdMesActual
    GROUP BY cb.FKIdAnio_SIS, cb.FKIdMes_SIS, cb.FKIdCuentaContable, cb.FKIdTipoCuenta_CONTA;

    UPDATE [CONTA].[MesActual]
    SET Actual = 0
    WHERE FKIdAnio_SIS = @v_FK_IdAnioActual
      AND FKIdMes_SIS = @v_FK_IdMesActual;

    INSERT INTO [CONTA].[MesActual]
    (
        FKIdAnio_SIS,
        FKIdMes_SIS,
        Actual,
        UsuarioCreacion,
        FechaCreacion,
        Activo
    )
    VALUES
    (
        @v_FK_IdAnioSiguiente,
        @v_FK_IdMesSiguiente,
        1,
        1,
        GETDATE(),
        1
    );

    SELECT
        @tipo = CONCAT('{', '"tipo":"', 'OK'),
        @message = CONCAT('Se cerro correctamente el mes de ', DATENAME(MONTH, DATEFROMPARTS(@v_FK_IdAnioActual, @v_FK_IdMesActual, 1)), ' ', CAST(@v_FK_IdAnioActual AS VARCHAR(10)));

    SELECT CAST(JSON_QUERY(CONCAT(@tipo, '"', ',', '"mensaje":"', @message, '"', ',', '"liga":": ', '', '"', '}')) AS NVARCHAR(4000)) AS ResultJson;
END
