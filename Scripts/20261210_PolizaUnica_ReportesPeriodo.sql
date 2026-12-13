SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [CONTA].[SP_SaldoMensual]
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
    FROM CONTA.Vw_PolizaContabilizacion AS cp
    INNER JOIN CONTA.Vw_DetalleContabilizacion AS cdp ON cdp.FKIdPoliza_CONTA = cp.PKIdPoliza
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
GO
--exec [CONTA].[SPR_Get_Balanza] '2024-01-01','2024-01-31',2,1,0


CREATE OR ALTER PROCEDURE [CONTA].[SPR_Get_Balanza]
(
@p_FecInicio nvarchar(24),
@p_FecFin nvarchar(24),
@p_nivel INT,
@p_UsaMesTrece INT,
@p_SoloCuentasPres INT
,
    @IdEmpresa INT = NULL,
    @IdEmpleado INT = NULL
)
AS
BEGIN
    SET FMTONLY OFF;
SET NOCOUNT ON;

    IF @p_nivel IS NULL OR @p_nivel <= 0
    BEGIN
        SET @p_nivel = 10;
    END;    


	DECLARE @p_FechaInicio DATE = @p_FecInicio,
	@p_FechaFin DATE = @p_FecFin

    DECLARE @v_FK_IdMesAnterior INT;
    DECLARE @v_FK_IdMesActual INT;
DECLARE @v_FK_IdAnioAnterior INT;
DECLARE @v_FK_IdAnioActual INT;
DECLARE @v_AnioActual INT;

DECLARE @v_FechaInicio Date;



SELECT @v_FK_IdMesActual = MONTH(@p_FechaInicio);
SELECT @v_AnioActual = YEAR (@p_FechaInicio);

SELECT @v_FK_IdAnioAnterior = PKIdAnio FROM SIS.Anio sa WHERE Clave = @v_AnioActual;

SET @v_FechaInicio = DATEFROMPARTS(@v_AnioActual, @v_FK_IdMesActual, 1);



If (@v_FK_IdMesActual = 1) BEGIN
SET @v_FK_IdMesAnterior = 12;
END
ELSE BEGIN
SET @v_FK_IdMesAnterior = @v_FK_IdMesActual - 1;
END

IF (@v_FK_IdMesAnterior = 12) BEGIN
SET @v_FK_IdAnioAnterior = @v_FK_IdAnioAnterior - 1;
END

If (@v_FK_IdMesAnterior = 12 AND @p_UsaMesTrece = 1) BEGIN
SET @v_FK_IdMesAnterior = 13;
END  


-- DEBUG
PRINT 'Fecha inicio'
PRINT @v_FechaInicio
PRINT @v_FK_IdAnioAnterior
PRINT @v_FK_IdMesAnterior
PRINT '*****************'
PRINT @v_AnioActual
PRINT @v_FK_IdMesActual
PRINT @v_FK_IdAnioActual


IF OBJECT_ID('tempdb..#tmp_balanza') IS NOT NULL DROP TABLE #tmp_balanza;
    CREATE TABLE #tmp_balanza
(
FKIdAnio_SIS INT
, FKIdMes_SIS INT
, FKIdCuentaContable INT
, FKIdTipoCuenta_CONTA int
, SaldoInicial DECIMAL(38,2)
, Cargos DECIMAL(38,2)
, Abonos DECIMAL(38,2)
, SaldoFinal DECIMAL(38,2)
, FechaCreacion datetime2(6)
);



IF OBJECT_ID('tempdb..#tmp_balanza_Agrup') IS NOT NULL DROP TABLE #tmp_balanza_Agrup;
CREATE TABLE #tmp_balanza_Agrup
(
FKIdAnio_SIS INT
, FKIdMes_SIS INT
, FKIdCuentaContable INT
, FKIdTipoCuenta_CONTA int
, Anio INT
, Mes VarChar(50)
, Cuenta VarChar(5)
, SubCuenta VarChar(5)
, SubSubCuenta VarChar(5)
, SubSubSubCuenta VarChar(5)
, SubSubSubSubCuenta VarChar(5)
, S5 VarChar(5)
, S6 VarChar(5)
, s7 VarChar(5)
, s8 VarChar(5)
, s9 VarChar(5)
, s10 VarChar(5)
, SaldoInicial DECIMAL(38,2)
, Cargos DECIMAL(38,2)
, Abonos DECIMAL(38,2)
, SaldoFinal DECIMAL(38,2)
, FechaCreacion datetime2(6)
);



IF OBJECT_ID('tempdb..#tmp_balanza_Agrup2') IS NOT NULL DROP TABLE #tmp_balanza_Agrup2;
CREATE TABLE #tmp_balanza_Agrup2
(
FKIdAnio_SIS INT
, FKIdMes_SIS INT
, Anio INT
, Mes VarChar(50)
, Cuentastr VarChar(50)
, EspaciosNivel Varchar(14)
, Nivel Varchar(2)
, SaldoInicial DECIMAL(38,2)
, Cargos DECIMAL(38,2)
, Abonos DECIMAL(38,2)
, SaldoFinal DECIMAL(38,2)
, FechaCreacion datetime2(6)
);



INSERT INTO #tmp_balanza
(FKIdAnio_SIS, FKIdMes_SIS, FKIdCuentaContable, FKIdTipoCuenta_CONTA, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)


SELECT @v_AnioActual AS FKIdAnio_SIS
, @v_FK_IdMesActual AS FKIdMes_SIS
, cb.FKIdCuentaContable
, scc2.FKIdTipoCuenta_CONTA
, ISNULL(cb.SaldoFinal, 0) AS SaldoInicial
, 0 AS Debe
, 0 AS Haber
, 0 as Saldo
, GETDATE()  
FROM CONTA.SaldoMensual cb
JOIN CONTA.CuentaContable scc2 ON cb.FKIdCuentaContable = scc2.PKIdCuentaContable  
WHERE cb.FKIdAnio_SIS = @v_FK_IdAnioAnterior
AND cb.FKIdMes_SIS =  @v_FK_IdMesAnterior
AND scc2.IsCuentaDetalle =1
AND cb.Activo = 1 AND scc2.Activo = 1

UNION ALL

SELECT @v_AnioActual AS FKIdAnio_SIS
, @v_FK_IdMesActual AS FKIdMes_SIS
, cdp.FKIdCuentaContable_CONTA
, scc.FKIdTipoCuenta_CONTA
, 0 as SaldoInicial
, SUM(cdp.ImporteDebe) AS Debe
, SUM( cdp.ImporteHaber) AS Haber
, 0 AS Saldo
, GETDATE()  
FROM CONTA.Vw_PolizaContabilizacion cp
JOIN CONTA.Vw_DetalleContabilizacion cdp ON cdp.FKIdPoliza_CONTA = cp.PKIdPoliza  
JOIN CONTA.CuentaContable scc ON cdp.FKIdCuentaContable_CONTA = scc.PKIdCuentaContable
WHERE cp.FechaPoliza >= @v_FechaInicio AND cp.FechaPoliza <= @p_FechaFin
AND scc.IsCuentaDetalle = 1
AND cp.Activo = 1 AND cdp.Activo = 1
GROUP BY scc.FKIdTipoCuenta_CONTA , cdp.FKIdCuentaContable_CONTA  
;

--SELECT * FROM #tmp_balanza


IF @p_SoloCuentasPres = 1 BEGIN

INSERT INTO #tmp_balanza_Agrup
  (FKIdAnio_SIS, FKIdMes_SIS, FKIdCuentaContable
, Anio
, Mes
, Cuenta
, SubCuenta
, SubSubCuenta
, SubSubSubCuenta
, SubSubSubSubCuenta
, S5
, S6
, s7
, s8
, s9
, s10
,SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)


SELECT cb.FKIdAnio_SIS
, cb.FKIdMes_SIS
, cb.FKIdCuentaContable
, sa.Clave as Anio
, sm.Descripcion as Mes
, scc.Cuenta
, scc.SubCuenta
, scc.SubSubCuenta
, scc.SubSubSubCuenta
, NULLIF(RIGHT('0000' + scc.SubSubSubSubCuenta,4),'') --scc.SubSubSubSubCuenta
, NULLIF(RIGHT('0000' + scc.s5,4),'')
, NULLIF(RIGHT('0000' + scc.s6,4),'')
, NULLIF(RIGHT('0000' + scc.s7,4),'')
, NULLIF(RIGHT('0000' + scc.s8,4),'')
, NULLIF(RIGHT('0000' + scc.s9,4),'')
, NULLIF(RIGHT('0000' + scc.s10,4),'')
, SUM(SaldoInicial) AS SaldoInicial
, SUM(Cargos) AS Cargos
, SUM(Abonos) AS Abonos

, CASE 	WHEN cb.FKIdTipoCuenta_CONTA = 1 THEN ISNULL(SUM(cb.SaldoInicial), 0) - ISNULL(SUM(cb.Cargos), 0) + ISNULL(SUM( cb.Abonos), 0)
		WHEN cb.FKIdTipoCuenta_CONTA = 2 THEN ISNULL(SUM(cb.SaldoInicial), 0) + ISNULL(SUM(cb.Cargos), 0) - ISNULL(SUM( cb.Abonos), 0)	
	END AS SaldoFinal	
, cb.FechaCreacion  
FROM #tmp_balanza cb
JOIN CONTA.CuentaContable scc ON cb.FKIdCuentaContable = scc.PKIdCuentaContable
JOIN SIS.Anio sa ON cb.FKIdAnio_SIS = sa.PKIdAnio
JOIN SIS.Mes sm ON cb.FKIdMes_SIS = sm.PKIdMes
WHERE scc.Cuenta = '8'
GROUP BY cb.FKIdAnio_SIS, cb.FKIdMes_SIS, cb.FKIdCuentaContable, cb.FechaCreacion, sa.Clave, sm.Descripcion
, scc.Cuenta
, scc.SubCuenta
, scc.SubSubCuenta
, scc.SubSubSubCuenta
, scc.SubSubSubSubCuenta
, scc.S5
, scc.S6
, scc.s7
, scc.s8
, scc.s9
, scc.s10
, cb.FKIdTipoCuenta_CONTA;


END
ELSE BEGIN

INSERT INTO #tmp_balanza_Agrup
  (FKIdAnio_SIS, FKIdMes_SIS, FKIdCuentaContable
, Anio
, Mes
, Cuenta
, SubCuenta
, SubSubCuenta
, SubSubSubCuenta
, SubSubSubSubCuenta
, S5
, S6
, s7
, s8
, s9
, s10
,SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)


SELECT cb.FKIdAnio_SIS
, cb.FKIdMes_SIS
, cb.FKIdCuentaContable
, sa.Clave as Anio
, sm.Descripcion as Mes
, scc.Cuenta
, scc.SubCuenta
, scc.SubSubCuenta
, scc.SubSubSubCuenta
, NULLIF(RIGHT('0000' + scc.SubSubSubSubCuenta,4),'') --scc.SubSubSubSubCuenta
, NULLIF(RIGHT('0000' + scc.s5,4),'')
, NULLIF(RIGHT('0000' + scc.s6,4),'')
, NULLIF(RIGHT('0000' + scc.s7,4),'')
, NULLIF(RIGHT('0000' + scc.s8,4),'')
, NULLIF(RIGHT('0000' + scc.s9,4),'')
, NULLIF(RIGHT('0000' + scc.s10,4),'')
, SUM(SaldoInicial) AS SaldoInicial
, SUM(Cargos) AS Cargos
, SUM(Abonos) AS Abonos
, CASE 	WHEN cb.FKIdTipoCuenta_CONTA = 1 THEN ISNULL(SUM(cb.SaldoInicial), 0) - ISNULL(SUM(cb.Cargos), 0) + ISNULL(SUM( cb.Abonos), 0)
		WHEN cb.FKIdTipoCuenta_CONTA = 2 THEN ISNULL(SUM(cb.SaldoInicial), 0) + ISNULL(SUM(cb.Cargos), 0) - ISNULL(SUM( cb.Abonos), 0)	
	  END AS SaldoFinal
, cb.FechaCreacion  
FROM #tmp_balanza cb
JOIN CONTA.CuentaContable scc ON cb.FKIdCuentaContable = scc.PKIdCuentaContable
JOIN SIS.Anio sa ON cb.FKIdAnio_SIS = sa.PKIdAnio
JOIN SIS.Mes sm ON cb.FKIdMes_SIS = sm.PKIdMes
GROUP BY cb.FKIdAnio_SIS, cb.FKIdMes_SIS, cb.FKIdCuentaContable, cb.FechaCreacion, sa.Clave, sm.Descripcion
, scc.Cuenta
, scc.SubCuenta
, scc.SubSubCuenta
, scc.SubSubSubCuenta
, scc.SubSubSubSubCuenta
, scc.S5
, scc.S6
, scc.s7
, scc.s8
, scc.s9
, scc.s10
, cb.FKIdTipoCuenta_CONTA;
END

--SELECT * FROM #tmp_balanza_Agrup

IF @p_nivel = 11 BEGIN


INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ' , S5, ' ', S6, ' ',  s7, ' ' , s8, ' ', s9, ' ',  s10) AS Cuentastr
,'          ' AS EspaciosNivel, '11' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, s7, s8, s9, s10, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6, ' ',  s7, ' ',  s8, ' ', s9, ' 0000' ) AS Cuentastr
,'         ' AS EspaciosNivel, '10' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, s7, s8, s9, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6, ' ',  s7, ' ',  s8, ' 0000', ' 0000') AS Cuentastr
,'        ' AS EspaciosNivel, '09' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta,  SubSubSubSubCuenta, S5,S6, s7, s8, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes,CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6, ' ',  s7, ' 0000', ' 0000', ' 0000') AS Cuentastr
,'       ' AS EspaciosNivel, '08' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, s7, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes,CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6,  ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'      ' AS EspaciosNivel, '07' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'     ' AS EspaciosNivel, '06' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta,  ' ', SubSubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'    ' AS EspaciosNivel, '05' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'   ' AS EspaciosNivel, '04' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'  ' AS EspaciosNivel,'03' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,' ' AS EspaciosNivel, '02' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' 0', ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'' EspaciosNivel, '01' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, FechaCreacion;

END
ELSE IF @p_nivel = 10 BEGIN

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6, ' ',  s7, ' ',  s8, ' ', s9, ' 0000' ) AS Cuentastr
,'         ' AS EspaciosNivel, '10' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, s7, s8, s9, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6, ' ',  s7, ' ',  s8, ' 0000', ' 0000') AS Cuentastr
,'        ' AS EspaciosNivel, '09' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta,  SubSubSubSubCuenta, S5,S6, s7, s8, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes,CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6, ' ',  s7, ' 0000', ' 0000', ' 0000') AS Cuentastr
,'       ' AS EspaciosNivel, '08' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, s7, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes,CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6,  ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'      ' AS EspaciosNivel, '07' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'     ' AS EspaciosNivel, '06' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta,  ' ', SubSubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'    ' AS EspaciosNivel, '05' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'   ' AS EspaciosNivel, '04' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'  ' AS EspaciosNivel, '03' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,' ' AS EspaciosNivel, '02' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' 0', ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'' EspaciosNivel, '01' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, FechaCreacion;

END
ELSE IF @p_nivel = 9 BEGIN

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6, ' ',  s7, ' ',  s8, ' 0000', ' 0000') AS Cuentastr
,'        ' AS EspaciosNivel, '09' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta,  SubSubSubSubCuenta, S5,S6, s7, s8, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes,CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6, ' ',  s7, ' 0000', ' 0000', ' 0000') AS Cuentastr
,'       ' AS EspaciosNivel, '08' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, s7, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes,CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6,  ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'      ' AS EspaciosNivel, '07' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'     ' AS EspaciosNivel, '06' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta,  ' ', SubSubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'    ' AS EspaciosNivel, '05' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'   ' AS EspaciosNivel, '04' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'  ' AS EspaciosNivel, '03' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,' ' AS EspaciosNivel, '02' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' 0', ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'' EspaciosNivel, '01' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, FechaCreacion;

END
ELSE IF @p_nivel = 8 BEGIN

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes,CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6, ' ',  s7, ' 0000', ' 0000', ' 0000') AS Cuentastr
,'       ' AS EspaciosNivel, '08' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, s7, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes,CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6,  ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'      ' AS EspaciosNivel, '07' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'     ' AS EspaciosNivel, '06' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta,  ' ', SubSubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'    ' AS EspaciosNivel, '05' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'   ' AS EspaciosNivel, '04' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'  ' AS EspaciosNivel, '03' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,' ' AS EspaciosNivel, '02' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' 0', ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'' EspaciosNivel, '01' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, FechaCreacion;

END
ELSE IF @p_nivel = 7 BEGIN

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes,CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' ', S6,  ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'      ' AS EspaciosNivel, '07' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, S6, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'     ' AS EspaciosNivel, '06' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta,  ' ', SubSubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'    ' AS EspaciosNivel, '05' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'   ' AS EspaciosNivel, '04' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'  ' AS EspaciosNivel, '03' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,' ' AS EspaciosNivel, '02' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' 0', ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'' EspaciosNivel, '01' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, FechaCreacion;

END
ELSE IF @p_nivel = 6 BEGIN

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' ', SubSubSubSubCuenta, ' ', S5, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'     ' AS EspaciosNivel, '06' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, S5, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta,  ' ', SubSubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'    ' AS EspaciosNivel, '05' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'   ' AS EspaciosNivel, '04' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'  ' AS EspaciosNivel, '03' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,' ' AS EspaciosNivel, '02' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' 0', ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'' EspaciosNivel, '01' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, FechaCreacion;
END

ELSE IF @p_nivel = 5 BEGIN

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta,  ' ', SubSubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'    ' AS EspaciosNivel, '05' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, SubSubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'   ' AS EspaciosNivel, '04' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'  ' AS EspaciosNivel, '03' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,' ' AS EspaciosNivel, '02' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' 0', ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'' EspaciosNivel, '01' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, FechaCreacion;

END
ELSE IF @p_nivel = 4 BEGIN

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' ', SubSubSubCuenta, ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'   ' AS EspaciosNivel, '04' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, SubSubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'  ' AS EspaciosNivel, '03' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,' ' AS EspaciosNivel, '02' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' 0', ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'' EspaciosNivel, '01' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, FechaCreacion;

END
ELSE IF @p_nivel = 3 BEGIN

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' ', SubSubCuenta, ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'  ' AS EspaciosNivel, '03' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, SubSubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,' ' AS EspaciosNivel, '02' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' 0', ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'' EspaciosNivel, '01' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, FechaCreacion;

END
ELSE IF @p_nivel = 2 BEGIN

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' ', SubCuenta, ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,' ' AS EspaciosNivel, '02' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, SubCuenta, FechaCreacion;

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' 0', ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'' EspaciosNivel, '01' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, FechaCreacion;


END
ELSE IF @p_nivel = 1 BEGIN

INSERT INTO #tmp_balanza_Agrup2 (FKIdAnio_SIS, FKIdMes_SIS,  Anio, Mes, Cuentastr, EspaciosNivel, Nivel, SaldoInicial, Cargos, Abonos, SaldoFinal, FechaCreacion)
SELECT FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, CONCAT( Cuenta, ' 0', ' 0', ' 0', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000', ' 0000') AS Cuentastr
,'' EspaciosNivel, '01' AS Nivel
,SUM(SaldoInicial) AS SaldoInicial, SUM(Cargos) AS Cargos, SUM(Abonos) AS Abonos, SUM(SaldoFinal) AS SaldoFinal, FechaCreacion
FROM #tmp_balanza_Agrup
GROUP BY FKIdAnio_SIS, FKIdMes_SIS, Anio, Mes, Cuenta, FechaCreacion;

END

--ELSE BEGIN

--  SELECT * FROM #tmp_balanza_Agrup;

--END

 SELECT
		ba2.FKIdAnio_SIS,
		ba2.FKIdMes_SIS,  
		ba2.Anio,
		ba2.Mes,
		CONCAT(EspaciosNivel, ba2.Cuentastr) as Cuenta,
		EspaciosNivel COLLATE Modern_Spanish_CI_AS + CASE WHEN vc.Nombre IS NULL THEN  'Configurar cuenta agrupadora' ELSE vc.Nombre END EspaciosNivel,
		ba2.SaldoInicial,
		ba2.Cargos,
		ba2.Abonos,
		ba2.SaldoFinal,
		ba2.FechaCreacion,
		@p_nivel nivel,
		YEAR(@p_FechaInicio) anio,
		UPPER(FORMAT(@p_FechaInicio, 'MMMM', 'es-ES')) AS NombreMes ,
		CONVERT(VARCHAR, @p_FechaFin, 103) FEcha

 FROM #tmp_balanza_Agrup2 ba2
 LEFT JOIN CONTA.VW_CUENTAS vc ON vc.ClaveOrd COLLATE Modern_Spanish_CI_AS = TRIM(' ' FROM ba2.Cuentastr) COLLATE Modern_Spanish_CI_AS
ORDER BY ba2.CuentaStr, Nivel;


END;
GO
--exec [CONTA].[SPR_LibroDiario] '2025-09-24','2025-09-24'

CREATE OR ALTER PROCEDURE [CONTA].[SPR_LibroDiario]
(
@p_FechaInicio2 nvarchar(24),
@p_FechaFin2 nvarchar(24)
,
    @IdEmpresa INT = NULL,
    @IdEmpleado INT = NULL
)
AS
BEGIN
SET NOCOUNT ON;    

DECLARE @p_FechaInicio DATE = @p_FechaInicio2, @p_FechaFin DATE = @p_FechaFin2

;WITH mireporte(Fecha
, NumEvento
, Asiento
, DocumentoFuente
, ContableCodigo
, ContableNombre
, PresupuestalCodigo
, PresupuestalNombre
, Descripcion
, ImporteDebe
, ImporteHaber
)
AS
(SELECT
cp.FechaPoliza AS Fecha
, row_number() over(order by cp.PKIdPoliza) AS NumEvento
, cp.ClavePoliza As Asiento
, CONCAT( ' ', case
when cp.FKIdTipoPoliza_SIS = 1 then 'Dr'
when cp.FKIdTipoPoliza_SIS = 2 then 'Eg'
when cp.FKIdTipoPoliza_SIS = 3 then 'Ig'
when cp.FKIdTipoPoliza_SIS = 4 then 'Pr'
end
, cp.ClavePoliza) as DocumentoFuente

, Case When LEFT (vcc.ClaveOrd, 1) <> '8' Then vcc.ClaveOrd  end AS ContableCodigo
, Case When LEFT (vcc.ClaveOrd, 1) <> '8' Then vcc.Nombre end AS ContableNombre
, Case When LEFT (vcc.ClaveOrd, 1) = '8' Then vcc.ClaveOrd end AS PresupuestalCodigo
, Case When LEFT (vcc.ClaveOrd, 1) = '8' Then vcc.Nombre end AS PresupuestalNombre
, cdp.Descripcion

, cdp.ImporteDebe
, cdp.ImporteHaber
FROM CONTA.Vw_PolizaContabilizacion cp
JOIN CONTA.Vw_DetalleContabilizacion cdp ON cp.PKIdPoliza = cdp.FKIdPoliza_CONTA
JOIN CONTA.VW_CUENTAS vcc on cdp.FKIdCuentaContable_CONTA = vcc.Pk_IdCuenta
WHERE cp.FechaPoliza >= @p_FechaInicio and cp.FechaPoliza < DATEADD(DAY, 1, @p_FechaFin)
)
--RESULTADO

SELECT Fecha=convert(nvarchar,Fecha,103 )
, NumEvento
, Asiento
, DocumentoFuente
, ContableCodigo
, ContableNombre
, PresupuestalCodigo
, PresupuestalNombre
, Descripcion
, CONCAT('$ ', FORMAT(CAST(ImporteDebe AS decimal(18, 2)), 'N2')) AS ImporteDebe
, CONCAT('$ ', FORMAT(CAST(ImporteHaber AS decimal(18, 2)), 'N2')) AS ImporteHaber
, Titulo = 'DEL ' + 
       FORMAT(@p_FechaInicio, 'dd \de MMMM \del yyyy', 'es-MX') + 
       ' AL ' + 
       FORMAT(@p_FechaFin, 'dd \de MMMM \del yyyy', 'es-MX')
FROM mireporte



END;
GO
CREATE OR ALTER PROCEDURE [CONTA].[SPR_LibroMayor]
    @p_FecInicio NVARCHAR(24) = NULL,
    @p_FecFin NVARCHAR(24) = NULL,
    @NumCuenta INT = NULL,
    @EsCierre INT = 0
,
    @IdEmpresa INT = NULL,
    @IdEmpleado INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET FMTONLY OFF;

    DECLARE @FechaInicio DATETIME = ISNULL(TRY_CONVERT(DATETIME, @p_FecInicio), GETDATE());
    DECLARE @FechaFin DATETIME = ISNULL(TRY_CONVERT(DATETIME, @p_FecFin), @FechaInicio);
    DECLARE @Mes_Inicio INT = MONTH(@FechaInicio);
    DECLARE @Mes_Fin INT = MONTH(@FechaFin);
    DECLARE @FKIdAnio_SIS INT = (SELECT TOP (1) [PKIdAnio] FROM [SIS].[Anio] WHERE [Clave] = YEAR(@FechaInicio));
    DECLARE @Fk_IdMes__SIS_Anterior INT = @Mes_Inicio - 1;
    DECLARE @Fk_IdAnio__SIS_Anterior INT = @FKIdAnio_SIS - 1;

    DECLARE @tablaFirma TABLE
    (
        id INT IDENTITY(1, 1) NOT NULL,
        Funcion NVARCHAR(64) NULL,
        Nombre NVARCHAR(254) NULL
    );

    INSERT INTO @tablaFirma (Funcion, Nombre)
    SELECT
        F.Funcion,
        CONCAT(P.Nombre, ' ', P.Paterno, ' ', P.Materno) AS Nombre
    FROM [SIS].[Reporte] AS R 
    INNER JOIN [SIS].[FirmaAutorizada] AS F  ON R.Pk_IdReporte = F.Fk_IdReporte__SIS
    INNER JOIN [RHCT].[Persona] AS P  ON F.Fk_IdPersona__RHCT = P.PK_IdPersona
    WHERE R.Controlador = 'RepLibroMayor'
      AND R.Activo = 1
      AND F.Activo = 1;

    DECLARE @Funcion1 NVARCHAR(64) = ISNULL((SELECT Funcion FROM @tablaFirma WHERE id = 1), N'');
    DECLARE @Funcion2 NVARCHAR(64) = ISNULL((SELECT Funcion FROM @tablaFirma WHERE id = 2), N'');
    DECLARE @Funcion3 NVARCHAR(64) = ISNULL((SELECT Funcion FROM @tablaFirma WHERE id = 3), N'');
    DECLARE @Nombre1 NVARCHAR(254) = ISNULL((SELECT Nombre FROM @tablaFirma WHERE id = 1), N'');
    DECLARE @Nombre2 NVARCHAR(254) = ISNULL((SELECT Nombre FROM @tablaFirma WHERE id = 2), N'');
    DECLARE @Nombre3 NVARCHAR(254) = ISNULL((SELECT Nombre FROM @tablaFirma WHERE id = 3), N'');
    DECLARE @Puesto1 NVARCHAR(254) = ISNULL((SELECT TOP (1) Puesto FROM [RHCT].[Persona] WHERE CONCAT(Nombre, ' ', Paterno, ' ', Materno) LIKE '%' + @Nombre1 + '%'), N'');
    DECLARE @Puesto2 NVARCHAR(254) = ISNULL((SELECT TOP (1) Puesto FROM [RHCT].[Persona] WHERE CONCAT(Nombre, ' ', Paterno, ' ', Materno) LIKE '%' + @Nombre2 + '%'), N'');
    DECLARE @Puesto3 NVARCHAR(254) = ISNULL((SELECT TOP (1) Puesto FROM [RHCT].[Persona] WHERE CONCAT(Nombre, ' ', Paterno, ' ', Materno) LIKE '%' + @Nombre3 + '%'), N'');

    IF @EsCierre = 1
    BEGIN
        SET @Mes_Inicio = 13;
        SET @Mes_Fin = 13;
    END;

    DECLARE @SaldoInicial TABLE (SaldoFinal DECIMAL(18, 2) NOT NULL);

    INSERT INTO @SaldoInicial (SaldoFinal)
    SELECT ISNULL(SaldoFinal, 0) AS SaldoFinal
    FROM [CONTA].[SaldoMensual]
    WHERE FKIdCuentaContable = @NumCuenta
      AND (
          (@Mes_Inicio = 1 AND FKIdMes_SIS = 13 AND FKIdAnio_SIS = @Fk_IdAnio__SIS_Anterior)
          OR
          (@Mes_Inicio <> 1 AND FKIdMes_SIS = @Fk_IdMes__SIS_Anterior AND FKIdAnio_SIS = @FKIdAnio_SIS)
      );

    DECLARE @tmp TABLE
    (
        num BIGINT NOT NULL,
        PKIdPoliza INT NOT NULL,
        PKIdPolizaDetalle INT NOT NULL,
        TipoCuenta NVARCHAR(10) NULL,
        Pk_IdCuenta INT NOT NULL,
        IniPeriodo VARCHAR(80) NULL,
        FinPeriodo VARCHAR(80) NULL,
        FechaActual VARCHAR(80) NULL,
        Cuenta VARCHAR(50) NULL,
        NombrePoliza VARCHAR(250) NULL,
        ClavePoliza VARCHAR(10) NULL,
        TipoPoliza VARCHAR(2) NULL,
        ConceptoMovimiento VARCHAR(631) NULL,
        SaldoInicial DECIMAL(18, 2) NOT NULL,
        Cargos DECIMAL(20, 4) NULL,
        Abonos DECIMAL(20, 4) NULL,
        Saldos DECIMAL(20, 4) NULL,
        TotalSaldos VARCHAR(1) NULL,
        totalCargos DECIMAL(38, 4) NULL,
        totalAbonos DECIMAL(38, 4) NULL,
        fechaPoliza VARCHAR(30) NULL,
        concepto VARCHAR(600) NULL
    );

    INSERT INTO @tmp
    (
        num,
        PKIdPoliza,
        PKIdPolizaDetalle,
        TipoCuenta,
        Pk_IdCuenta,
        IniPeriodo,
        FinPeriodo,
        FechaActual,
        Cuenta,
        NombrePoliza,
        ClavePoliza,
        TipoPoliza,
        ConceptoMovimiento,
        SaldoInicial,
        Cargos,
        Abonos,
        Saldos,
        TotalSaldos,
        totalCargos,
        totalAbonos,
        fechaPoliza,
        concepto
    )
    SELECT
        ROW_NUMBER() OVER (ORDER BY p.PKIdPoliza, dp.PKIdPolizaDetalle) AS num,
        p.PKIdPoliza,
        dp.PKIdPolizaDetalle,
        cc.TipoCuenta,
        cc.Pk_IdCuenta,
        CAST([dbo].[FechaMesNumeroToFechaMesNombre](CONVERT(VARCHAR(8), @FechaInicio, 112), 0) AS VARCHAR(80)) AS IniPeriodo,
        CAST([dbo].[FechaMesNumeroToFechaMesNombre](CONVERT(VARCHAR(8), @FechaFin, 112), 0) AS VARCHAR(80)) AS FinPeriodo,
        CAST([dbo].[FechaMesNumeroToFechaMesNombre](CONVERT(VARCHAR(8), GETDATE(), 112), 1) AS VARCHAR(80)) AS FechaActual,
        CAST(cc.ClaveOrd AS VARCHAR(50)) AS Cuenta,
        CAST(cc.Nombre AS VARCHAR(250)) AS NombrePoliza,
        CAST(p.ClavePoliza AS VARCHAR(10)) AS ClavePoliza,
        CAST(CASE
            WHEN p.FKIdTipoPoliza_SIS = 1 THEN 'Dr'
            WHEN p.FKIdTipoPoliza_SIS = 2 THEN 'Eg'
            WHEN p.FKIdTipoPoliza_SIS = 3 THEN 'Ig'
            WHEN p.FKIdTipoPoliza_SIS = 4 THEN 'Pr'
        END AS VARCHAR(2)) AS TipoPoliza,
        CAST(CONVERT(VARCHAR(10), p.FechaPoliza, 103) + ' ' + ISNULL(dp.Descripcion, '') AS VARCHAR(631)) AS ConceptoMovimiento,
        ISNULL((SELECT SUM(SaldoFinal) FROM @SaldoInicial), 0) AS SaldoInicial,
        dp.ImporteDebe AS Cargos,
        dp.ImporteHaber AS Abonos,
        dp.ImporteDebe AS Saldos,
        CAST('' AS VARCHAR(1)) AS TotalSaldos,
        (
            SELECT SUM(dp2.ImporteDebe)
            FROM CONTA.Vw_DetalleContabilizacion AS dp2
            INNER JOIN CONTA.Vw_PolizaContabilizacion AS p2 ON dp2.FKIdPoliza_CONTA = p2.PKIdPoliza
            INNER JOIN [CONTA].[VW_CUENTAS] AS cc2 ON dp2.FKIdCuentaContable_CONTA = cc2.Pk_IdCuenta
            WHERE cc2.Pk_IdCuenta = @NumCuenta
              AND p2.FechaPoliza BETWEEN @FechaInicio AND @FechaFin
              AND p2.FKIdMes_SIS BETWEEN @Mes_Inicio AND @Mes_Fin
              AND p2.Activo = 1
        ) AS totalCargos,
        (
            SELECT SUM(dp2.ImporteHaber)
            FROM CONTA.Vw_DetalleContabilizacion AS dp2
            INNER JOIN CONTA.Vw_PolizaContabilizacion AS p2 ON dp2.FKIdPoliza_CONTA = p2.PKIdPoliza
            INNER JOIN [CONTA].[VW_CUENTAS] AS cc2 ON dp2.FKIdCuentaContable_CONTA = cc2.Pk_IdCuenta
            WHERE cc2.Pk_IdCuenta = @NumCuenta
              AND p2.FechaPoliza BETWEEN @FechaInicio AND @FechaFin
              AND p2.FKIdMes_SIS BETWEEN @Mes_Inicio AND @Mes_Fin
              AND p2.Activo = 1
        ) AS totalAbonos,
        CAST(CONVERT(VARCHAR(10), p.FechaPoliza, 103) AS VARCHAR(30)) AS fechaPoliza,
        CAST(dp.Descripcion AS VARCHAR(600)) AS concepto
    FROM CONTA.Vw_DetalleContabilizacion AS dp
    INNER JOIN CONTA.Vw_PolizaContabilizacion AS p ON dp.FKIdPoliza_CONTA = p.PKIdPoliza
    INNER JOIN [CONTA].[VW_CUENTAS] AS cc ON dp.FKIdCuentaContable_CONTA = cc.Pk_IdCuenta
    WHERE cc.Pk_IdCuenta = @NumCuenta
      AND p.FechaPoliza BETWEEN @FechaInicio AND @FechaFin
      AND p.FKIdMes_SIS BETWEEN @Mes_Inicio AND @Mes_Fin
      AND p.Activo = 1;

    UPDATE T
    SET Saldos = CASE
        WHEN T.TipoCuenta = '1' THEN T.SaldoInicial - ISNULL(T.Cargos, 0) + ISNULL(T.Abonos, 0)
        WHEN T.TipoCuenta = '2' THEN T.SaldoInicial + ISNULL(T.Cargos, 0) - ISNULL(T.Abonos, 0)
        ELSE T.SaldoInicial + ISNULL(T.Cargos, 0) - ISNULL(T.Abonos, 0)
    END
    FROM @tmp AS T
    WHERE T.num = 1;

    DECLARE @TotalRegistros INT = (SELECT COUNT(num) FROM @tmp);
    DECLARE @Indice INT = 2;
    DECLARE @SaldoInicialActual DECIMAL(20, 4) = (SELECT Saldos FROM @tmp WHERE num = 1);

    WHILE @Indice <= @TotalRegistros
    BEGIN
        UPDATE T
        SET Saldos = CASE
            WHEN T.TipoCuenta = '1' THEN @SaldoInicialActual - ISNULL(T.Cargos, 0) + ISNULL(T.Abonos, 0)
            WHEN T.TipoCuenta = '2' THEN @SaldoInicialActual + ISNULL(T.Cargos, 0) - ISNULL(T.Abonos, 0)
            ELSE @SaldoInicialActual + ISNULL(T.Cargos, 0) - ISNULL(T.Abonos, 0)
        END
        FROM @tmp AS T
        WHERE T.num = @Indice;

        SET @SaldoInicialActual = (SELECT Saldos FROM @tmp WHERE num = @Indice);
        SET @Indice = @Indice + 1;
    END;

    SELECT
        num,
        PKIdPoliza,
        PKIdPolizaDetalle,
        TipoCuenta,
        Pk_IdCuenta,
        IniPeriodo,
        FinPeriodo,
        FechaActual,
        Cuenta,
        NombrePoliza,
        ClavePoliza,
        TipoPoliza,
        ConceptoMovimiento,
        SaldoInicial,
        Cargos,
        Abonos,
        Saldos,
        TotalSaldos,
        totalCargos,
        totalAbonos,
        fechaPoliza,
        concepto,
        CAST(@Funcion1 AS NVARCHAR(64)) AS Funcion1,
        CAST(@Funcion2 AS NVARCHAR(64)) AS Funcion2,
        CAST(@Funcion3 AS NVARCHAR(64)) AS Funcion3,
        CAST(@Nombre1 AS NVARCHAR(254)) AS Nombre1,
        CAST(@Nombre2 AS NVARCHAR(254)) AS Nombre2,
        CAST(@Nombre3 AS NVARCHAR(254)) AS Nombre3,
        CAST(@Puesto1 AS NVARCHAR(254)) AS Puesto1,
        CAST(@Puesto2 AS NVARCHAR(254)) AS Puesto2,
        CAST(@Puesto3 AS NVARCHAR(254)) AS Puesto3,
        CAST(CONCAT('DEL ', FORMAT(@FechaInicio, 'dd \de MMMM \del yyyy', 'es-MX'), ' AL ', FORMAT(@FechaFin, 'dd \de MMMM \del yyyy', 'es-MX')) AS NVARCHAR(128)) AS Titulo
    FROM @tmp
    ORDER BY num;
END
GO
/*
select * from sis.Pantalla where Nombre like '%auxili%'
~/ReporteAuxConta
exec [CONTA].[SPR_RepAuxiliares] '2024-01-01', '2024-01-30', 259568
*/
CREATE OR ALTER PROCEDURE [CONTA].[SPR_RepAuxiliares]
(
   @p_FecInicio nvarchar(24), -- = '20250101', 
	@p_FecFin nvarchar(24),-- = '20250131', 
    @p_Fk_ICuentaContable INT
,
    @IdEmpresa INT = NULL,
    @IdEmpleado INT = NULL
)
AS
BEGIN
    SET FMTONLY OFF;
    SET NOCOUNT ON;


	DECLARE @p_FechaInicio DATETIME2(3) = @p_FecInicio, 
    @p_FechaFin DATETIME2(3) = @p_FecFin

    DECLARE @v_Mes_Inicio INT;
    --DECLARE @v_Mes_Fin INT;
    DECLARE @v_Fk_IdAnio__SIS INT;
    DECLARE @v_FK_IdMesAnterior INT;
    DECLARE @v_FK_IdAnioAnterior INT;
   -- DECLARE @v_TotalRegistros INT;
    DECLARE @v_Indice INT;
    DECLARE @v_SaldoInicial DECIMAL(18, 2);
    --DECLARE @v_Fk_ICuentaContable INT;

	-- Se configura el mes año anterior 
    SET @v_Mes_Inicio = MONTH(@p_FechaInicio);
    --SET @v_Mes_Fin = MONTH(@p_FechaFin);    
    SELECT @v_Fk_IdAnio__SIS = YEAR(@p_FechaInicio);
	
	SET @v_FK_IdMesAnterior = (CASE WHEN @v_Mes_Inicio = 1 THEN 13 ELSE @v_Mes_Inicio - 1 END);

	SET @v_FK_IdAnioAnterior = (CASE WHEN @v_Mes_Inicio = 1  THEN @v_Fk_IdAnio__SIS - 1 ELSE @v_Fk_IdAnio__SIS  END);


    -- Drop temp table if it exists
    IF OBJECT_ID('tempdb..#tmp_saldoInicial') IS NOT NULL DROP TABLE #tmp_saldoInicial;

    -- Create temp table
    CREATE TABLE #tmp_saldoInicial (SaldoFinal DECIMAL(18, 2));

    -- Insert saldo inicial
    INSERT INTO #tmp_saldoInicial (SaldoFinal)
    SELECT ISNULL(SaldoFinal, 0)
    FROM CONTA.SaldoMensual
    WHERE FKIdCuentaContable = @p_Fk_ICuentaContable
    AND (
        ( FKIdMes_SIS = @v_FK_IdMesAnterior
         
        AND FKIdAnio_SIS = @v_FK_IdAnioAnterior)
    );
	
	--DEBUG 
	--SELECT * FROM #tmp_saldoInicial

    -- Drop temp table if it exists
    IF OBJECT_ID('tempdb..#tmp_data') IS NOT NULL DROP TABLE #tmp_data;

    -- Create temp table
    CREATE TABLE #tmp_data (
        Num INT IDENTITY(1,1),
        PKIdPoliza INT,
        PKIdPolizaDetalle INT,
        FKIdTipoCuenta_CONTA INT,
        PKIdCuentaContable INT,
        IniPeriodo NVARCHAR(50),
        FinPeriodo NVARCHAR(50),
        FechaActual NVARCHAR(50),
        Cuenta NVARCHAR(250),
        NombrePoliza NVARCHAR(250),
        ClavePoliza NVARCHAR(250),
        TipoPoliza NVARCHAR(50),
        ConceptoMovimiento NVARCHAR(500),
        SaldoInicial DECIMAL(20, 2),
        Cargos DECIMAL(20, 2),
        Abonos DECIMAL(20, 2),
        Saldos DECIMAL(20, 2),
        TotalSaldos NVARCHAR(250),
        totalCargos DECIMAL(20, 2),
        totalAbonos DECIMAL(20, 2)
    );

    -- Insert data
    INSERT INTO #tmp_data (
        PKIdPoliza, PKIdPolizaDetalle, FKIdTipoCuenta_CONTA, PKIdCuentaContable,
        IniPeriodo, FinPeriodo, FechaActual, Cuenta, NombrePoliza, ClavePoliza, TipoPoliza,
        ConceptoMovimiento, SaldoInicial, Cargos, Abonos, Saldos, TotalSaldos, totalCargos, totalAbonos
    )
    SELECT  
        p.PKIdPoliza, dp.PKIdPolizaDetalle, cc.TipoCuenta, cc.Pk_IdCuenta,
        FORMAT(@p_FechaInicio, 'MMMM yyyy') AS IniPeriodo,
        FORMAT(@p_FechaFin, 'MMMM yyyy') AS FinPeriodo,
        FORMAT(GETDATE(), 'dd/MM/yyyy') AS FechaActual,
        cc.ClaveNombre AS Cuenta, p.NombrePoliza, p.ClavePoliza,
        CASE 
            WHEN FKIdTipoPoliza_SIS = 1 THEN 'Dr'
            WHEN FKIdTipoPoliza_SIS = 2 THEN 'Eg'
            WHEN FKIdTipoPoliza_SIS = 3 THEN 'Ig'
            WHEN FKIdTipoPoliza_SIS = 4 THEN 'Pr'
        END AS TipoPoliza,
        FORMAT(p.FechaPoliza, 'dd/MM/yyyy') + ' ' + dp.Descripcion AS ConceptoMovimiento,
        ISNULL((SELECT SaldoFinal FROM #tmp_saldoInicial), 0) AS SaldoInicial,
        dp.ImporteDebe AS Cargos, dp.ImporteHaber AS Abonos,
        dp.ImporteDebe AS Saldos, '' AS TotalSaldos,
        (SELECT SUM(ImporteDebe) FROM CONTA.Vw_DetalleContabilizacion dp 
         INNER JOIN CONTA.Vw_PolizaContabilizacion p ON dp.FKIdPoliza_CONTA = p.PKIdPoliza 
         WHERE p.FechaPoliza BETWEEN @p_FechaInicio AND @p_FechaFin
         AND dp.FKIdCuentaContable_CONTA = @p_Fk_ICuentaContable) AS totalCargos,
        (SELECT SUM(ImporteHaber) FROM CONTA.Vw_DetalleContabilizacion dp 
         INNER JOIN CONTA.Vw_PolizaContabilizacion p ON dp.FKIdPoliza_CONTA = p.PKIdPoliza 
         WHERE p.FechaPoliza BETWEEN @p_FechaInicio AND @p_FechaFin
         AND dp.FKIdCuentaContable_CONTA = @p_Fk_ICuentaContable) AS totalAbonos
    FROM CONTA.Vw_DetalleContabilizacion dp 
    INNER JOIN CONTA.Vw_PolizaContabilizacion p ON dp.FKIdPoliza_CONTA = p.PKIdPoliza 
    INNER JOIN CONTA.VW_CUENTAS cc ON dp.FKIdCuentaContable_CONTA = cc.Pk_IdCuenta
    WHERE cc.Pk_IdCuenta = @p_Fk_ICuentaContable
    AND p.FechaPoliza BETWEEN @p_FechaInicio AND @p_FechaFin
	AND dp.Activo = 1 AND p.Activo = 1 ;

	--DEBUG
	--SELECT * from #tmp_data

    -- Update saldo calculation
    DECLARE @v_Saldo DECIMAL(20, 2),
			@v_Cargo DECIMAL(20, 2), 
			@v_Abono DECIMAL(20, 2);
    DECLARE c CURSOR FOR 
    SELECT Num, SaldoInicial, Cargos, Abonos  FROM #tmp_data ORDER BY Num;
    
    OPEN c;
    FETCH NEXT FROM c INTO @v_Indice, @v_SaldoInicial, @v_Cargo, @v_Abono;

    WHILE @@FETCH_STATUS = 0
    BEGIN
		If @v_Indice  > 1
		  SET @v_SaldoInicial = @v_Saldo
        SET @v_Saldo = @v_SaldoInicial + @v_Cargo - @v_Abono
		/*  DEBUG
		print @v_Indice
		print 'Saldo inicial: ' + Cast(@v_SaldoInicial AS Varchar(20))
		print 'Cargos: ' + Cast(@v_Cargo AS Varchar(20))
		print 'Abonos: ' + Cast(@v_Abono AS Varchar(20))
		print 'Saldo : ' + Cast(@v_Saldo AS Varchar(20))*/
        
        UPDATE #tmp_data 
		SET Saldos = @v_Saldo , SaldoInicial = @v_SaldoInicial
		WHERE Num = @v_Indice;
		

        FETCH NEXT FROM c INTO  @v_Indice, @v_SaldoInicial, @v_Cargo, @v_Abono;
    END;

    CLOSE c;
    DEALLOCATE c;

    -- Return results
    SELECT *
	 , Titulo = CAST(CONCAT('Del ' , FORMAT(@p_FechaInicio, 'dd \de MMMM \del yyyy', 'es-MX') , ' AL ' ,  FORMAT(@p_FechaFin, 'dd \de MMMM \del yyyy', 'es-MX')) AS NVARCHAR(128))
	FROM #tmp_data ORDER BY Num;
END;
GO
-- exec [CONTA].[SPR_RepEstatCuentaBancario] '2024-01-01', '2024-01-30', 259568
CREATE OR ALTER PROCEDURE [CONTA].[SPR_RepEstatCuentaBancario]
	  @p_FecInicio nvarchar(24),
	  @p_FecFin nvarchar(24),
	  @p_Fk_ICuentaContable INT

,
    @IdEmpresa INT = NULL,
    @IdEmpleado INT = NULL
AS
BEGIN
    SET FMTONLY OFF;
	SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
	SET NOCOUNT ON;
		
	DECLARE @p_FechaInicio DATETIME2(3) = @p_FecInicio, 
    @p_FechaFin DATETIME2(3) = @p_FecFin

    DECLARE @v_Mes_Inicio INT;
    DECLARE @v_Fk_IdAnio__SIS INT;
    DECLARE @v_FK_IdMesAnterior INT;
    DECLARE @v_FK_IdAnioAnterior INT;
    DECLARE @v_Indice INT;
    DECLARE @v_SaldoInicial DECIMAL(18, 2);

	-- Se configura el mes año anterior 
    SET @v_Mes_Inicio = MONTH(@p_FechaInicio);
    --SET @v_Mes_Fin = MONTH(@p_FechaFin);    
    SELECT @v_Fk_IdAnio__SIS = YEAR(@p_FechaInicio);
	
	SET @v_FK_IdMesAnterior = (CASE WHEN @v_Mes_Inicio = 1 THEN 13 ELSE @v_Mes_Inicio - 1 END);

	SET @v_FK_IdAnioAnterior = (CASE WHEN @v_Mes_Inicio = 1  THEN @v_Fk_IdAnio__SIS - 1 ELSE @v_Fk_IdAnio__SIS  END);

	
	DECLARE @tablaFirma as table (
	id  [int] IDENTITY(1,1) NOT NULL,
	Funcion NVARCHAR(64) NULL,
	Nombre NVARCHAR(254) NULL
	)

	INSERT INTO @tablaFirma (Funcion,Nombre)
	SELECT F.Funcion, Nombre = CONCAT (P.Nombre,' ' ,p.Paterno, ' ' ,p.Materno)
		FROM [SIS].[Reporte] R 
		JOIN [SIS].[FirmaAutorizada] F  ON R.Pk_IdReporte = F.Fk_IdReporte__SIS
		join [RHCT].[Persona] P  ON F.Fk_IdPersona__RHCT = P.PK_IdPersona
		WHERE R.Controlador = 'RepEstatCuentaBancario'
		AND R.Activo = 1
		AND F.Activo = 1

	DECLARE @Funcion1 NVARCHAR(64) = ISNULL((SELECT Funcion FROM @tablaFirma WHERE ID = 1),'')
	DECLARE @Funcion2 NVARCHAR(64) = ISNULL((SELECT Funcion FROM @tablaFirma WHERE ID = 2),'')
	DECLARE @Funcion3 NVARCHAR(64) = ISNULL((SELECT Funcion FROM @tablaFirma WHERE ID = 3),'')
									 											  
	DECLARE @Nombre1 NVARCHAR(254) = ISNULL((SELECT Nombre FROM @tablaFirma WHERE ID = 1) ,'')
	DECLARE @Nombre2 NVARCHAR(254) = ISNULL((SELECT Nombre FROM @tablaFirma WHERE ID = 2) ,'')
	DECLARE @Nombre3 NVARCHAR(254) = ISNULL((SELECT Nombre FROM @tablaFirma WHERE ID = 3) ,'')

	DECLARE @Puesto1 NVARCHAR(254) = ISNULL((SELECT TOP 1 Puesto FROM Rhct.Persona WHERE CONCAT(Nombre, ' ', paterno, ' ' , materno) like '%' + @Nombre1 + '%') ,'')
	DECLARE @Puesto2 NVARCHAR(254) = ISNULL((SELECT TOP 1 Puesto FROM Rhct.Persona WHERE CONCAT(Nombre, ' ', paterno, ' ' , materno) like '%' + @Nombre2 + '%') ,'')
	DECLARE @Puesto3 NVARCHAR(254) = ISNULL((SELECT TOP 1 Puesto FROM Rhct.Persona WHERE CONCAT(Nombre, ' ', paterno, ' ' , materno) like '%' + @Nombre3 + '%') ,'')
	--****
	
    -- Drop temp table if it exists
    IF OBJECT_ID('tempdb..#tmp_saldoInicial') IS NOT NULL DROP TABLE #tmp_saldoInicial;

    -- Create temp table
    CREATE TABLE #tmp_saldoInicial (SaldoFinal DECIMAL(18, 2));

    -- Insert saldo inicial
    INSERT INTO #tmp_saldoInicial (SaldoFinal)
    SELECT ISNULL(SaldoFinal, 0)
    FROM CONTA.SaldoMensual
    WHERE FKIdCuentaContable = @p_Fk_ICuentaContable
    AND (
        ( FKIdMes_SIS = @v_FK_IdMesAnterior
         
        AND FKIdAnio_SIS = @v_FK_IdAnioAnterior)
    );
	
	--DEBUG 
	--SELECT * FROM #tmp_saldoInicial

    -- Drop temp table if it exists
    IF OBJECT_ID('tempdb..#tmp_data') IS NOT NULL DROP TABLE #tmp_data;

    -- Create temp table
    CREATE TABLE #tmp_data (
        Num INT IDENTITY(1,1),
        PKIdPoliza INT,
        PKIdPolizaDetalle INT,
        FKIdTipoCuenta_CONTA INT,
        PKIdCuentaContable INT,
        IniPeriodo NVARCHAR(50),
        FinPeriodo NVARCHAR(50),
        FechaActual NVARCHAR(50),
        Cuenta NVARCHAR(250),
        NombrePoliza NVARCHAR(250),
        ClavePoliza NVARCHAR(250),
        TipoPoliza NVARCHAR(50),
        ConceptoMovimiento NVARCHAR(500),
        SaldoInicial DECIMAL(20, 2),
        Cargos DECIMAL(20, 2),
        Abonos DECIMAL(20, 2),
        Saldos DECIMAL(20, 2),
    );

    -- Insert data
    INSERT INTO #tmp_data (
        PKIdPoliza, PKIdPolizaDetalle, FKIdTipoCuenta_CONTA, PKIdCuentaContable,
        IniPeriodo, FinPeriodo, FechaActual, Cuenta, NombrePoliza, ClavePoliza, TipoPoliza,
        ConceptoMovimiento, SaldoInicial, Cargos, Abonos, Saldos
    )
    SELECT  
        p.PKIdPoliza
		, dp.PKIdPolizaDetalle
		, cc.TipoCuenta
		, cc.Pk_IdCuenta
		, FORMAT(@p_FechaInicio, 'MMMM yyyy') AS IniPeriodo
		, FORMAT(@p_FechaFin, 'MMMM yyyy') AS FinPeriodo
		, p.FechaPoliza  AS FechaActual -- FORMAT(GETDATE(), 'dd/MM/yyyy')
		, cc.ClaveNombre AS Cuenta
		, p.NombrePoliza
		, p.ClavePoliza
		, CASE 
			WHEN FKIdTipoPoliza_SIS = 1 THEN 'Dr'
			WHEN FKIdTipoPoliza_SIS = 2 THEN 'Eg'
			WHEN FKIdTipoPoliza_SIS = 3 THEN 'Ig'
			WHEN FKIdTipoPoliza_SIS = 4 THEN 'Pr'
		  END AS TipoPoliza
		, FORMAT(p.FechaPoliza, 'dd/MM/yyyy') + ' ' + dp.Descripcion AS ConceptoMovimiento
		, ISNULL((SELECT SaldoFinal FROM #tmp_saldoInicial), 0) AS SaldoInicial
		, dp.ImporteDebe AS Cargos
		, dp.ImporteHaber AS Abonos
		, dp.ImporteDebe AS Saldos		
	FROM CONTA.Vw_DetalleContabilizacion dp 
		INNER JOIN CONTA.Vw_PolizaContabilizacion p ON dp.FKIdPoliza_CONTA = p.PKIdPoliza 
		INNER JOIN CONTA.VW_CUENTAS cc ON dp.FKIdCuentaContable_CONTA = cc.Pk_IdCuenta
    WHERE cc.Pk_IdCuenta = @p_Fk_ICuentaContable
		AND p.FechaPoliza BETWEEN @p_FechaInicio AND @p_FechaFin
		AND dp.Activo = 1 AND p.Activo = 1 
	ORDER BY p.PKIdPoliza;

    -- Update saldo calculation
    DECLARE @v_Saldo DECIMAL(20, 2),
			@v_Cargo DECIMAL(20, 2), 
			@v_Abono DECIMAL(20, 2);
    DECLARE c CURSOR FOR 
    SELECT Num, SaldoInicial, Cargos, Abonos  FROM #tmp_data ORDER BY Num;
    
    OPEN c;
    FETCH NEXT FROM c INTO @v_Indice, @v_SaldoInicial, @v_Cargo, @v_Abono;

    WHILE @@FETCH_STATUS = 0
    BEGIN
		If @v_Indice  > 1
		  SET @v_SaldoInicial = @v_Saldo

        SET @v_Saldo = @v_SaldoInicial + @v_Cargo - @v_Abono
		/*  DEBUG
		print @v_Indice
		print 'Saldo inicial: ' + Cast(@v_SaldoInicial AS Varchar(20))
		print 'Cargos: ' + Cast(@v_Cargo AS Varchar(20))
		print 'Abonos: ' + Cast(@v_Abono AS Varchar(20))
		print 'Saldo : ' + Cast(@v_Saldo AS Varchar(20))*/
        
        UPDATE #tmp_data 
		SET Saldos = @v_Saldo , SaldoInicial = @v_SaldoInicial
		WHERE Num = @v_Indice;
		

        FETCH NEXT FROM c INTO  @v_Indice, @v_SaldoInicial, @v_Cargo, @v_Abono;
    END;

    CLOSE c;
    DEALLOCATE c;
	
	SELECT  PKIdPoliza AS ID
			, Cuenta AS [nocuenta]
			, '530802' AS[nociente]
			,  'IFT 980201 GG3' AS [rfc]
			, FechaActual AS [fechoper]
			, ClavePoliza AS [mov]
			, TipoPoliza AS [clave]
			, NombrePoliza AS [concepto]
			, ConceptoMovimiento AS [ref]
			, SaldoInicial As saldoinicial  -- OJO, Este campo es nuevo
			, Cargos AS cargo
			, Abonos AS abono
			, Saldos AS saldo
	INTO #tblRepEstatCuentaBancario	
	FROM #tmp_data
	ORDER BY Num
	--***
	
	--FIN
	SELECT *,@Funcion1 Funcion1
		,@Funcion2 Funcion2
		,@Funcion3 Funcion3
		,@Nombre1 Nombre1
		,@Nombre2 Nombre2
		,@Nombre3 Nombre3
		,@Puesto1 Puesto1
		,@Puesto2 Puesto2
		,@Puesto3 Puesto3
		, Titulo = CAST(CONCAT('PERIODO DEL ' , FORMAT(@p_FechaInicio, 'dd \de MMMM \del yyyy', 'es-MX') , ' AL ' ,  FORMAT(@p_FechaFin, 'dd \de MMMM \del yyyy', 'es-MX')) AS NVARCHAR(128))
	FROM #tblRepEstatCuentaBancario
	
END
GO
-- exec [CONTA].[SPR_RepEstatCuentaCuPa]  '2024-01-01', '2024-01-30', 259568
CREATE OR ALTER PROCEDURE [CONTA].[SPR_RepEstatCuentaCuPa]
	  @p_FecInicio nvarchar(24),
	  @p_FecFin nvarchar(24),
	  @p_Fk_ICuentaContable INT
,
    @IdEmpresa INT = NULL,
    @IdEmpleado INT = NULL
AS
BEGIN
    SET FMTONLY OFF;
	SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
	SET NOCOUNT ON;
	
	DECLARE @p_FechaInicio DATETIME2(3) = @p_FecInicio, 
    @p_FechaFin DATETIME2(3) = @p_FecFin

    DECLARE @v_Mes_Inicio INT;
    DECLARE @v_Fk_IdAnio__SIS INT;
    DECLARE @v_FK_IdMesAnterior INT;
    DECLARE @v_FK_IdAnioAnterior INT;
    DECLARE @v_Indice INT;
    DECLARE @v_SaldoInicial DECIMAL(18, 2);

	-- Se configura el mes año anterior 
    SET @v_Mes_Inicio = MONTH(@p_FechaInicio);
    --SET @v_Mes_Fin = MONTH(@p_FechaFin);    
    SELECT @v_Fk_IdAnio__SIS = YEAR(@p_FechaInicio);
	
	SET @v_FK_IdMesAnterior = (CASE WHEN @v_Mes_Inicio = 1 THEN 13 ELSE @v_Mes_Inicio - 1 END);

	SET @v_FK_IdAnioAnterior = (CASE WHEN @v_Mes_Inicio = 1  THEN @v_Fk_IdAnio__SIS - 1 ELSE @v_Fk_IdAnio__SIS  END);
	
	DECLARE @tablaFirma as table (
	id  [int] IDENTITY(1,1) NOT NULL,
	Funcion NVARCHAR(64) NULL,
	Nombre NVARCHAR(254) NULL
	)

	INSERT INTO @tablaFirma (Funcion,Nombre)
	SELECT F.Funcion, Nombre = CONCAT (P.Nombre,' ' ,p.Paterno, ' ' ,p.Materno)
		FROM [SIS].[Reporte] R 
		JOIN [SIS].[FirmaAutorizada] F  ON R.Pk_IdReporte = F.Fk_IdReporte__SIS
		join [RHCT].[Persona] P  ON F.Fk_IdPersona__RHCT = P.PK_IdPersona
		WHERE R.Controlador = 'RepEstatCuentaCuPa'
		AND R.Activo = 1
		AND F.Activo = 1

	DECLARE @Funcion1 NVARCHAR(64) = ISNULL((SELECT Funcion FROM @tablaFirma WHERE ID = 1),'')
	DECLARE @Funcion2 NVARCHAR(64) = ISNULL((SELECT Funcion FROM @tablaFirma WHERE ID = 2),'')
	DECLARE @Funcion3 NVARCHAR(64) = ISNULL((SELECT Funcion FROM @tablaFirma WHERE ID = 3),'')
									 											  
	DECLARE @Nombre1 NVARCHAR(254) = ISNULL((SELECT Nombre FROM @tablaFirma WHERE ID = 1) ,'')
	DECLARE @Nombre2 NVARCHAR(254) = ISNULL((SELECT Nombre FROM @tablaFirma WHERE ID = 2) ,'')
	DECLARE @Nombre3 NVARCHAR(254) = ISNULL((SELECT Nombre FROM @tablaFirma WHERE ID = 3) ,'')

	DECLARE @Puesto1 NVARCHAR(254) = ISNULL((SELECT TOP 1 Puesto FROM Rhct.Persona WHERE CONCAT(Nombre, ' ', paterno, ' ' , materno) like '%' + @Nombre1 + '%') ,'')
	DECLARE @Puesto2 NVARCHAR(254) = ISNULL((SELECT TOP 1 Puesto FROM Rhct.Persona WHERE CONCAT(Nombre, ' ', paterno, ' ' , materno) like '%' + @Nombre2 + '%') ,'')
	DECLARE @Puesto3 NVARCHAR(254) = ISNULL((SELECT TOP 1 Puesto FROM Rhct.Persona WHERE CONCAT(Nombre, ' ', paterno, ' ' , materno) like '%' + @Nombre3 + '%') ,'')

		--****
	
    -- Drop temp table if it exists
    IF OBJECT_ID('tempdb..#tmp_saldoInicial') IS NOT NULL DROP TABLE #tmp_saldoInicial;

    -- Create temp table
    CREATE TABLE #tmp_saldoInicial (SaldoFinal DECIMAL(18, 2));

    -- Insert saldo inicial
    INSERT INTO #tmp_saldoInicial (SaldoFinal)
    SELECT ISNULL(SaldoFinal, 0)
    FROM CONTA.SaldoMensual
    WHERE FKIdCuentaContable = @p_Fk_ICuentaContable
    AND (
        ( FKIdMes_SIS = @v_FK_IdMesAnterior
         
        AND FKIdAnio_SIS = @v_FK_IdAnioAnterior)
    );
	
	--DEBUG 
	--SELECT * FROM #tmp_saldoInicial

    -- Drop temp table if it exists
    IF OBJECT_ID('tempdb..#tmp_data') IS NOT NULL DROP TABLE #tmp_data;

    -- Create temp table
    CREATE TABLE #tmp_data (
        Num INT IDENTITY(1,1),
        PKIdPoliza INT,
        PKIdPolizaDetalle INT,
        FKIdTipoCuenta_CONTA INT,
        PKIdCuentaContable INT,
        IniPeriodo NVARCHAR(50),
        FinPeriodo NVARCHAR(50),
        FechaActual NVARCHAR(50),
        Cuenta NVARCHAR(250),
        NombrePoliza NVARCHAR(250),
        ClavePoliza NVARCHAR(250),
        TipoPoliza NVARCHAR(50),
        ConceptoMovimiento NVARCHAR(500),
        SaldoInicial DECIMAL(20, 2),
        Cargos DECIMAL(20, 2),
        Abonos DECIMAL(20, 2),
        Saldos DECIMAL(20, 2),
    );

    -- Insert data
    INSERT INTO #tmp_data (
        PKIdPoliza, PKIdPolizaDetalle, FKIdTipoCuenta_CONTA, PKIdCuentaContable,
        IniPeriodo, FinPeriodo, FechaActual, Cuenta, NombrePoliza, ClavePoliza, TipoPoliza,
        ConceptoMovimiento, SaldoInicial, Cargos, Abonos, Saldos
    )
    SELECT  
        p.PKIdPoliza
		, dp.PKIdPolizaDetalle
		, cc.TipoCuenta
		, cc.Pk_IdCuenta
		, FORMAT(@p_FechaInicio, 'MMMM yyyy') AS IniPeriodo
		, FORMAT(@p_FechaFin, 'MMMM yyyy') AS FinPeriodo
		, p.FechaPoliza  AS FechaActual -- FORMAT(GETDATE(), 'dd/MM/yyyy')
		, cc.ClaveNombre AS Cuenta
		, p.NombrePoliza
		, p.ClavePoliza
		, CASE 
			WHEN FKIdTipoPoliza_SIS = 1 THEN 'Dr'
			WHEN FKIdTipoPoliza_SIS = 2 THEN 'Eg'
			WHEN FKIdTipoPoliza_SIS = 3 THEN 'Ig'
			WHEN FKIdTipoPoliza_SIS = 4 THEN 'Pr'
		  END AS TipoPoliza
		, FORMAT(p.FechaPoliza, 'dd/MM/yyyy') + ' ' + dp.Descripcion AS ConceptoMovimiento
		, ISNULL((SELECT SaldoFinal FROM #tmp_saldoInicial), 0) AS SaldoInicial
		, dp.ImporteDebe AS Cargos
		, dp.ImporteHaber AS Abonos
		, dp.ImporteDebe AS Saldos		
	FROM CONTA.Vw_DetalleContabilizacion dp 
		INNER JOIN CONTA.Vw_PolizaContabilizacion p ON dp.FKIdPoliza_CONTA = p.PKIdPoliza 
		INNER JOIN CONTA.VW_CUENTAS cc ON dp.FKIdCuentaContable_CONTA = cc.Pk_IdCuenta
    WHERE cc.Pk_IdCuenta = @p_Fk_ICuentaContable
		AND p.FechaPoliza BETWEEN @p_FechaInicio AND @p_FechaFin
		AND dp.Activo = 1 AND p.Activo = 1 
	ORDER BY p.PKIdPoliza;

    -- Update saldo calculation
    DECLARE @v_Saldo DECIMAL(20, 2),
			@v_Cargo DECIMAL(20, 2), 
			@v_Abono DECIMAL(20, 2);
    DECLARE c CURSOR FOR 
    SELECT Num, SaldoInicial, Cargos, Abonos  FROM #tmp_data ORDER BY Num;
    
    OPEN c;
    FETCH NEXT FROM c INTO @v_Indice, @v_SaldoInicial, @v_Cargo, @v_Abono;

    WHILE @@FETCH_STATUS = 0
    BEGIN
		If @v_Indice  > 1
		  SET @v_SaldoInicial = @v_Saldo

        SET @v_Saldo = @v_SaldoInicial + @v_Cargo - @v_Abono
		/*  DEBUG
		print @v_Indice
		print 'Saldo inicial: ' + Cast(@v_SaldoInicial AS Varchar(20))
		print 'Cargos: ' + Cast(@v_Cargo AS Varchar(20))
		print 'Abonos: ' + Cast(@v_Abono AS Varchar(20))
		print 'Saldo : ' + Cast(@v_Saldo AS Varchar(20))*/
        
        UPDATE #tmp_data 
		SET Saldos = @v_Saldo , SaldoInicial = @v_SaldoInicial
		WHERE Num = @v_Indice;
		

        FETCH NEXT FROM c INTO  @v_Indice, @v_SaldoInicial, @v_Cargo, @v_Abono;
    END;

    CLOSE c;
    DEALLOCATE c;
	
	SELECT  PKIdPoliza AS ID
			, Cuenta AS [nocuenta]
			, '530802' AS[nociente]
			,  'IFT 980201 GG3' AS [rfc]
			, FechaActual AS [fechoper]
			, ClavePoliza AS [mov]
			, TipoPoliza AS [clave]
			, NombrePoliza AS [concepto]
			, ConceptoMovimiento AS [ref]
			, SaldoInicial As saldoinicial  -- OJO, Este campo es nuevo
			, Cargos AS cargo
			, Abonos AS abono
			, Saldos AS saldo
	INTO #tblRepEstatCuentaCuPa	
	FROM #tmp_data
	ORDER BY Num
	--***
	--FIN
	SELECT *,@Funcion1 Funcion1
		,@Funcion2 Funcion2
		,@Funcion3 Funcion3
		,@Nombre1 Nombre1
		,@Nombre2 Nombre2
		,@Nombre3 Nombre3
		,@Puesto1 Puesto1
		,@Puesto2 Puesto2
		,@Puesto3 Puesto3
		, Titulo = CAST(CONCAT('PERIODO DEL ' , FORMAT(@p_FechaInicio, 'dd \de MMMM \del yyyy', 'es-MX') , ' AL ' ,  FORMAT(@p_FechaFin, 'dd \de MMMM \del yyyy', 'es-MX')) AS NVARCHAR(128))
	FROM #tblRepEstatCuentaCuPa
	
END
GO
CREATE OR ALTER PROCEDURE [CONTA].[SPR_EstadoAnaliticoActivo_DevEx]
		  @FechaInicio datetime = null
		 ,@FechaFin datetime = null
		 ,@PK_IdMes__SIS int
,
    @IdEmpresa INT = NULL,
    @IdEmpleado INT = NULL
		AS
BEGIN
	SET NOCOUNT ON;
	SET FMTONLY OFF;
	declare @Anio int = (select PKIdAnio from sis.anio where Clave =  datepart(yyyy,@FechaInicio))
	      , @AnioAnterior int = (select top 1 a.PKIdAnio from SIS.Anio a where a.Clave = year(@FechaInicio) - 1)
          , @Mes int = @PK_IdMes__SIS
		  , @TMPSaldoAnt nvarchar(max)
		  , @TMP_Cargos nvarchar(max)
		  , @TMP_Abonos nvarchar(max)
		  , @FechaBase datetime;
	--- EFM Se declaró la variable para la impresión por nivel

Set @FechaBase=CAST(STR(YEAR(@FechaInicio))+'/01/'+ STR(DAY(@FechaInicio)) AS date)

CREATE TABLE #SaldoAnt (FK_IdCuentaContable__CONTA INT, SaldoAnterior DECIMAL(18,2), Cuenta NVARCHAR(6), PKIdTipoCuenta INT);

	SET @TMPSaldoAnt = '
	SELECT
		CC.PKIdCuentaContable AS FK_IdCuentaContable__CONTA
		,SaldoAnterior = case when '+ CAST(@Mes AS varchar)  +' =  1 and '+CAST(@Anio AS VARCHAR)+' = 4 then ISNULL(SUM(DP.ImporteDebe),0) - ISNULL(SUM(DP.ImporteHaber),0)
							  when '+ CAST(@Mes AS VARCHAR)  +' =  1 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
		                      when '+ CAST(@Mes AS VARCHAR)  +' =  2 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  when '+ CAST(@Mes AS varchar)  +' =  3 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  when '+ CAST(@Mes AS VARCHAR)  +' =  4 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  when '+ CAST(@Mes AS VARCHAR)  +' =  5 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  when '+ CAST(@Mes AS VARCHAR)  +' =  6 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  when '+ CAST(@Mes AS VARCHAR)  +' =  7 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  when '+ CAST(@Mes AS VARCHAR)  +' =  8 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  when '+ CAST(@Mes AS VARCHAR)  +' =  9 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  when '+ CAST(@Mes AS VARCHAR)  +' = 10 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  when '+ CAST(@Mes AS VARCHAR)  +' = 11 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  when '+ CAST(@Mes AS VARCHAR)  +' = 12 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  when '+ CAST(@Mes AS VARCHAR)  +' = 13 then (select SaldoFinal from conta.SaldoInicialBalanzaComprobacion sa where sa.FKIdAnio_SIS = '+ cast(@AnioAnterior as varchar) +' and sa.FKIdMes_SIS = 13 and cc.PKIdCuentaContable = sa.FKIdCuentaContable)
							  end 
		,cc.Cuenta
		,tc.PKIdTipoCuenta
	FROM CONTA.CuentaContable CC INNER JOIN CONTA.Vw_DetalleContabilizacion DP ON CC.PKIdCuentaContable = DP.FKIdCuentaContable_CONTA 
	                           INNER JOIN CONTA.Vw_PolizaContabilizacion P         ON DP.FKIdPoliza_CONTA = P.PKIdPoliza 
							   INNER JOIN Conta.TipoCuenta TC      ON CC.FKIdTipoCuenta_CONTA = TC.PKIdTipoCuenta
	WHERE CC.Activo = 1 '
	 
IF @Mes = 13 BEGIN   
SET @TMPSaldoAnt = @TMPSaldoAnt + 'AND CC.S6 NOT LIKE '''+CAST(0000 AS VARCHAR)+'''
	                               AND TC.PKIdTipoCuenta IN (1,2) -- 1 ACREEDORA, 2 DEUDORA
	                               ---AND (DP.ImporteDebe != 0 AND DP.ImporteHaber != 0)
	                               And P.FKIdAnio_SIS >3   -- Se creo la poliza 20200 para mostrar los resultados del año 2014 y se metio en diciembre del 14 pero en el ejercicio 2015
	                               							--Fk_IdAnio = 4.
	                               							--Esta linea debe removerse tan pronto se solventen las diferencias de 2014  
	                               							--ROG
	                               GROUP BY CC.PKIdCuentaContable,tc.Descripcion, Cuenta, PKIdTipoCuenta
	                               ORDER BY CC.PKIdCuentaContable'
END
ELSE BEGIN
SET @TMPSaldoAnt = @TMPSaldoAnt + 'AND P.FechaPoliza < '''+CAST(@FechaInicio AS varchar)+''' 
	                               AND CC.S6 NOT LIKE '''+CAST(0000 AS VARCHAR)+'''
	                               AND TC.PKIdTipoCuenta IN (1,2) -- 1 ACREEDORA, 2 DEUDORA
	                              --- AND (DP.ImporteDebe != 0 AND DP.ImporteHaber != 0)
	                               And P.FKIdAnio_SIS >3   -- Se creo la poliza 20200 para mostrar los resultados del año 2014 y se metio en diciembre del 14 pero en el ejercicio 2015
	                               							--Fk_IdAnio = 4.
	                               							--Esta linea debe removerse tan pronto se solventen las diferencias de 2014  
	                               							--ROG
	                               GROUP BY CC.PKIdCuentaContable,tc.Descripcion, Cuenta, PKIdTipoCuenta
	                               ORDER BY CC.PKIdCuentaContable'
END
---SELECT @TMPSaldoAnt
INSERT INTO #SaldoAnt EXEC SP_EXECUTESQL @TMPSaldoAnt;
---EFM MUESTRA SALDOS ANTERIORES
---SELECT 'MUESTRA SALDOS ANTERIORES' 
---SELECT * FROM #SaldoAnt WHERE FK_IdCuentaContable__CONTA IN (8,9) ;
---
--00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
	SELECT CC.PKIdCuentaContable FK_IdCuentaContable__CONTA,
		   ISNULL((SELECT TOP 1 SA.SaldoAnterior
					FROM #SaldoAnt SA
					WHERE SA.FK_IdCuentaContable__CONTA = CC.PKIdCuentaContable),0) AS SaldoAnterior
	INTO #SaldoAnt1
	FROM CONTA.CuentaContable CC
	WHERE CC.Activo = 1
	AND CC.S6 NOT LIKE '0000'

---EFM MUESTRA SALDOS ANTERIORES #SaldoAnt1
---SELECT 'MUESTRA SALDOS ANTERIORES #SaldoAnt1' 
---SELECT * FROM #SaldoAnt1 WHERE FK_IdCuentaContable__CONTA IN (8,9);

	/*Cargos
	Se calcula como la sumatoria de todos los DEBE de todas las cuentas acreedoras o deudoras con fecha de movimiento mayor al parámeto @FechaInicio
	*/

	set @TMP_Cargos = '	select 
				    		 CC.PKIdCuentaContable FK_IdCuentaContable__CONTA
				    		,sum(DP.ImporteDebe) Debe
				    		,cc.Cuenta
						from CONTA.CuentaContable CC inner join CONTA.Vw_DetalleContabilizacion DP  on CC.PKIdCuentaContable = DP.FKIdCuentaContable_CONTA 
												   inner join CONTA.Vw_PolizaContabilizacion P          on DP.FKIdPoliza_CONTA = P.PKIdPoliza 
												   inner join Conta.TipoCuenta TC       on CC.FKIdTipoCuenta_CONTA = TC.PKIdTipoCuenta'
	
	IF @Mes = 13 begin 
	set @TMP_Cargos = @TMP_Cargos + ' where P.FKIdMes_SIS = '+ cast(@Mes as varchar)+' and FKIdAnio_SIS = '+ cast((select a.PKIdAnio from sis.Anio a where a.Clave = year(@FechaInicio)) as varchar)+'
										and DP.ImporteDebe != 0
									  	and PKIdTipoCuenta in (1, 2)
									  	and CC.Activo = 1 
									  group by CC.PKIdCuentaContable, cc.Cuenta
									  order by CC.PKIdCuentaContable asc'
	end
	else begin
	set @TMP_Cargos = @TMP_Cargos + ' where P.FechaPoliza between '''+cast(@FechaBase as varchar)+''' and '''+ cast(@FechaFin as varchar)+'''
										---and p.FKIdMes_SIS = '+cast(@Mes as varchar)+' 
										and DP.ImporteDebe != 0 
										and PKIdTipoCuenta in (1, 2)
										and CC.Activo = 1 
									  group by CC.PKIdCuentaContable, cc.Cuenta
									  order by CC.PKIdCuentaContable asc' 
	end

	CREATE TABLE #Cargos (FK_IdCuentaContable__CONTA int, Debe decimal(18, 2), Cuenta int)
	INSERT INTO #Cargos exec sp_executesql @TMP_Cargos;

---EFM MUESTRA CARGOS (sin salida de depuracion)

/*Abonos
	Se calcula como la sumatoria de todos los HABER de todas las cuentas acreedoras o deudoras con fecha de movimiento mayoy al parámeto @FechaInicio
	*/
	set @TMP_Cargos = '	select 
							 CC.PKIdCuentaContable FK_IdCuentaContable__CONTA
							,sum(DP.ImporteHaber) Haber
						from CONTA.CuentaContable CC inner join CONTA.Vw_DetalleContabilizacion DP  on CC.PKIdCuentaContable = DP.FKIdCuentaContable_CONTA 
												   inner join CONTA.Vw_PolizaContabilizacion P          on DP.FKIdPoliza_CONTA = P.PKIdPoliza 
												   inner join Conta.TipoCuenta TC       on CC.FKIdTipoCuenta_CONTA = TC.PKIdTipoCuenta'

	IF @Mes = 13 begin 
	set @TMP_Cargos = @TMP_Cargos + ' where P.FKIdMes_SIS = '+ cast(@Mes as varchar)+' and FKIdAnio_SIS = '+ cast((select a.PKIdAnio from sis.Anio a where a.Clave = year(@FechaInicio)) as varchar)+'
									  	and PKIdTipoCuenta in (1, 2)
										and DP.ImporteHaber != 0 
										and CC.Activo = 1 
									  group by CC.PKIdCuentaContable
									  order by CC.PKIdCuentaContable asc'
	end
	else begin
	set @TMP_Cargos = @TMP_Cargos + ' where P.FechaPoliza between '''+ cast(@FechaBase as varchar)+''' and '''+cast(@FechaFin as varchar)+'''
										---and p.FKIdMes_SIS = '+cast(@Mes as varchar)+'
										and PKIdTipoCuenta in (1, 2)
										and DP.ImporteHaber != 0 
										and CC.Activo = 1 
									  group by CC.PKIdCuentaContable
									  order by CC.PKIdCuentaContable asc' 
	end
	
	
		
	CREATE TABLE #Abonos (FK_IdCuentaContable__CONTA int, Haber decimal(18, 2))
	INSERT INTO #Abonos exec sp_executesql @TMP_Cargos;
---EFM MUESTRA ABONOS (sin salida de depuracion)
	
	--#AuxConta es la balanza para todas las cuentas nivel 6 (S6 !='0000'),
		--estos son nuestros datos de trabajo por que sólo se pueden 
		--hacer detalles de poliza a estas cuentas y todas las demás son cuentas agrupadoras o de mayor

	SELECT
	SA.FK_IdCuentaContable__CONTA
	,CC.Cuenta,CC.SubCuenta,CC.SubSubCuenta,CC.SubSubSubCuenta,CC.SubSubSubSubCuenta,CC.S5,CC.S6
	,SA.SaldoAnterior SaldoAnterior
	,ISNULL((SELECT C.Debe FROM #Cargos C WHERE C.FK_IdCuentaContable__CONTA = SA.FK_IdCuentaContable__CONTA),0) AS IMPORTE_DEBE
	,ISNULL((SELECT A.Haber FROM #Abonos A WHERE A.FK_IdCuentaContable__CONTA = SA.FK_IdCuentaContable__CONTA),0) AS IMPORTE_HABER
	-- 1 Acredora
	-- 2 Deudora
	,IMPORTE_TOTAL = case when cc.FKIdTipoCuenta_CONTA = 1 then SA.SaldoAnterior - ISNULL((SELECT C.Debe FROM #Cargos C WHERE C.FK_IdCuentaContable__CONTA = sa.FK_IdCuentaContable__CONTA),0) + ISNULL((SELECT A.Haber FROM #Abonos A WHERE A.FK_IdCuentaContable__CONTA = sa.FK_IdCuentaContable__CONTA),0)
	                      when cc.FKIdTipoCuenta_CONTA = 2 then SA.SaldoAnterior + ISNULL((SELECT C.Debe FROM #Cargos C WHERE C.FK_IdCuentaContable__CONTA = sa.FK_IdCuentaContable__CONTA),0) - ISNULL((SELECT A.Haber FROM #Abonos A WHERE A.FK_IdCuentaContable__CONTA = sa.FK_IdCuentaContable__CONTA),0)
					 end
	--,SA.SaldoAnterior
	--	+ISNULL((SELECT C.Debe FROM #Cargos C WHERE C.FK_IdCuentaContable__CONTA = sa.FK_IdCuentaContable__CONTA),0)
	--	-ISNULL((SELECT A.Haber FROM #Abonos A WHERE A.FK_IdCuentaContable__CONTA = sa.FK_IdCuentaContable__CONTA),0) AS IMPORTE_TOTAL
	INTO #AuxConta
	FROM #SaldoAnt1 SA INNER JOIN CONTA.CuentaContable CC
	ON SA.FK_IdCuentaContable__CONTA = CC.PKIdCuentaContable
	Where CC.Activo = 1  --ROG20161131
	ORDER BY CC.Cuenta,CC.SubCuenta,CC.SubSubCuenta,CC.SubSubSubCuenta,CC.SubSubSubSubCuenta,CC.S5,CC.S6

---EFM CREA AUXILIAR CON LAS 3 CONSULTAS ANTERIORES (sin salida de depuracion)
	
	--@Balanza almacenará los valores calculados de las agrupación según el nivel de cada cuenta, es la Balanza propiamente dicha
DECLARE @Balanza TABLE (
	FKIdCuentaContable_CONTA int
	, IMPORTE_ANTERIOR decimal(18,2)
	, IMPORTE_DEBE decimal(18,2)
	, IMPORTE_HABER decimal(18,2)
	, IMPORTE_TOTAL decimal(18,2)
)

	-- Variables para el cursor
DECLARE @PKIdCuentaContable INT,
	@Cuenta nvarchar(1),
	@SubCuenta nvarchar(1),
	@SubSubCuenta nvarchar(1),
	@SubSubSubCuenta nvarchar(1),
	@SubSubSubSubCuenta nvarchar(1),
	@S5 nvarchar(1),
	@S6 nvarchar(4)

	--Inicia Cursor 
DECLARE CuentaContableCursor CURSOR
FOR	SELECT
		PKIdCuentaContable
		,Cuenta
		,SubCuenta
		,SubSubCuenta
		,SubSubSubCuenta
		,SubSubSubSubCuenta
		,S5
		,S6
	 FROM CONTA.CuentaContable
	 WHERE Activo = 1
OPEN CuentaContableCursor
FETCH NEXT FROM CuentaContableCursor
INTO
		@PKIdCuentaContable
		,@Cuenta
		,@SubCuenta
		,@SubSubCuenta
		,@SubSubSubCuenta
		,@SubSubSubSubCuenta
		,@S5
		,@S6
WHILE @@FETCH_STATUS = 0
	BEGIN

	IF @S6 != '0000'
	BEGIN
		--PRINT  @Cuenta+@SubCuenta+@SubSubCuenta+@SubSubSubCuenta+@SubSubSubSubCuenta+@S5+@S6+' - Es nivel 6'
		--efm
		--IF @NIVEL>=6
			--BEGIN 
			INSERT INTO @Balanza( FKIdCuentaContable_CONTA,IMPORTE_ANTERIOR, IMPORTE_DEBE, IMPORTE_HABER, IMPORTE_TOTAL)
			SELECT AC.FK_IdCuentaContable__CONTA, AC.SaldoAnterior, AC.IMPORTE_DEBE,AC.IMPORTE_HABER,AC.IMPORTE_TOTAL
			FROM #AuxConta AC
			WHERE AC.FK_IdCuentaContable__CONTA = @PKIdCuentaContable
			--END

	END
	ELSE
		BEGIN
		IF @S5 != '0'
		BEGIN
			--PRINT  @Cuenta+@SubCuenta+@SubSubCuenta+@SubSubSubCuenta+@SubSubSubSubCuenta+@S5+@S6+' - Es nivel 5'
			----efm
			--IF @NIVEL>=5
			--	BEGIN 
					INSERT INTO @Balanza(FKIdCuentaContable_CONTA,IMPORTE_ANTERIOR, IMPORTE_DEBE, IMPORTE_HABER, IMPORTE_TOTAL)
					SELECT @PKIdCuentaContable, ISNULL(SUM(AC.SaldoAnterior),0),ISNULL(SUM(AC.IMPORTE_DEBE),0),ISNULL(SUM(AC.IMPORTE_HABER),0),ISNULL(SUM(AC.IMPORTE_TOTAL),0)
					FROM #AuxConta AC
					WHERE @Cuenta = AC.Cuenta
					AND @SubCuenta = AC.SubCuenta
					AND @SubSubCuenta = AC.SubSubCuenta
					AND @SubSubSubCuenta = AC.SubSubSubCuenta
					AND @SubSubSubSubCuenta = AC.SubSubSubSubCuenta
					AND @S5 = AC.S5
				--END
		END
		ELSE
			BEGIN
			IF @SubSubSubSubCuenta != '0'
			BEGIN
				--PRINT  @Cuenta+@SubCuenta+@SubSubCuenta+@SubSubSubCuenta+@SubSubSubSubCuenta+@S5+@S6+' - Es nivel 4'
				----efm
				--IF @NIVEL>=4
				--	BEGIN 
						INSERT INTO @Balanza(FKIdCuentaContable_CONTA,IMPORTE_ANTERIOR, IMPORTE_DEBE, IMPORTE_HABER, IMPORTE_TOTAL)
						SELECT @PKIdCuentaContable, ISNULL(SUM(AC.SaldoAnterior),0),ISNULL(SUM(AC.IMPORTE_DEBE),0),ISNULL(SUM(AC.IMPORTE_HABER),0),ISNULL(SUM(AC.IMPORTE_TOTAL),0)
						FROM #AuxConta AC
						WHERE @Cuenta = AC.Cuenta
						AND @SubCuenta = AC.SubCuenta
						AND @SubSubCuenta = AC.SubSubCuenta
						AND @SubSubSubCuenta = AC.SubSubSubCuenta
						AND @SubSubSubSubCuenta = AC.SubSubSubSubCuenta
					--END
			END
			ELSE
				BEGIN
				IF @SubSubSubCuenta != '0'
				BEGIN
					--PRINT  @Cuenta+@SubCuenta+@SubSubCuenta+@SubSubSubCuenta+@SubSubSubSubCuenta+@S5+@S6+' - Es nivel 3'
					----efm
					--IF @NIVEL>=3
					--	BEGIN 
							INSERT INTO @Balanza(FKIdCuentaContable_CONTA,IMPORTE_ANTERIOR, IMPORTE_DEBE, IMPORTE_HABER, IMPORTE_TOTAL)
							SELECT @PKIdCuentaContable, ISNULL(SUM(AC.SaldoAnterior),0),ISNULL(SUM(AC.IMPORTE_DEBE),0),ISNULL(SUM(AC.IMPORTE_HABER),0),ISNULL(SUM(AC.IMPORTE_TOTAL),0)
							FROM #AuxConta AC
							WHERE @Cuenta = AC.Cuenta
							AND @SubCuenta = AC.SubCuenta
							AND @SubSubCuenta = AC.SubSubCuenta
							AND @SubSubSubCuenta = AC.SubSubSubCuenta
						--END
				END
				ELSE
					BEGIN
					IF @SubSubCuenta != '0'
					BEGIN
						--PRINT  @Cuenta+@SubCuenta+@SubSubCuenta+@SubSubSubCuenta+@SubSubSubSubCuenta+@S5+@S6+' - Es nivel 2'
						INSERT INTO @Balanza(FKIdCuentaContable_CONTA,IMPORTE_ANTERIOR, IMPORTE_DEBE, IMPORTE_HABER, IMPORTE_TOTAL)
						SELECT @PKIdCuentaContable, ISNULL(SUM(AC.SaldoAnterior),0),ISNULL(SUM(AC.IMPORTE_DEBE),0),ISNULL(SUM(AC.IMPORTE_HABER),0),ISNULL(SUM(AC.IMPORTE_TOTAL),0)
						FROM #AuxConta AC
						WHERE @Cuenta = AC.Cuenta
						AND @SubCuenta = AC.SubCuenta
						AND @SubSubCuenta = AC.SubSubCuenta
					END
					ELSE
						BEGIN
						IF @SubCuenta != '0' BEGIN
							--PRINT  @Cuenta+@SubCuenta+@SubSubCuenta+@SubSubSubCuenta+@SubSubSubSubCuenta+@S5+@S6+' - Es nivel 1'
							INSERT INTO @Balanza(FKIdCuentaContable_CONTA,IMPORTE_ANTERIOR, IMPORTE_DEBE, IMPORTE_HABER, IMPORTE_TOTAL)
							SELECT @PKIdCuentaContable, ISNULL(SUM(AC.SaldoAnterior),0),ISNULL(SUM(AC.IMPORTE_DEBE),0),ISNULL(SUM(AC.IMPORTE_HABER),0),ISNULL(SUM(AC.IMPORTE_TOTAL),0)
							FROM #AuxConta AC
							WHERE @Cuenta = AC.Cuenta
							AND @SubCuenta = AC.SubCuenta
						END
						ELSE
							BEGIN
								--PRINT  @Cuenta+@SubCuenta+@SubSubCuenta+@SubSubSubCuenta+@SubSubSubSubCuenta+@S5+@S6+' - Es nivel 0'
								INSERT INTO @Balanza(FKIdCuentaContable_CONTA,IMPORTE_ANTERIOR, IMPORTE_DEBE, IMPORTE_HABER, IMPORTE_TOTAL)
								SELECT @PKIdCuentaContable, ISNULL(SUM(AC.SaldoAnterior),0),ISNULL(SUM(AC.IMPORTE_DEBE),0),ISNULL(SUM(AC.IMPORTE_HABER),0),ISNULL(SUM(AC.IMPORTE_TOTAL),0)
								FROM #AuxConta AC
								WHERE @Cuenta = AC.Cuenta
						END
					END
				END
			END
		END
	END
	

	FETCH NEXT FROM CuentaContableCursor
	INTO
		@PKIdCuentaContable
		,@Cuenta
		,@SubCuenta
		,@SubSubCuenta
		,@SubSubSubCuenta
		,@SubSubSubSubCuenta
		,@S5
		,@S6
	END
CLOSE CuentaContableCursor;
DEALLOCATE CuentaContableCursor;
	

	declare @SaldoAnterior decimal(20,2) = (select sum(SaldoAnterior) - (select sum(SaldoAnterior) from #SaldoAnt where Cuenta = 1 and PKIdTipoCuenta = 2)   
	                                        from #SaldoAnt where Cuenta = 1 and PKIdTipoCuenta = 1)
	
	     if (@Mes = 1 and Year(@FechaInicio) ! = '2015') set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdAnio_SIS  = (select PKIdAnio from sis.anio where clave =  year(@FechaInicio) - 1) and FKIdMes_SIS = 13 )
	else if (@Mes = 2 ) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 1	AND FKIdAnio_SIS = @Anio)
	else if (@Mes = 3 ) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 2	AND FKIdAnio_SIS = @Anio)
	else if (@Mes = 4 ) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 3	AND FKIdAnio_SIS = @Anio)
	else if (@Mes = 5 ) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 4	AND FKIdAnio_SIS = @Anio)
	else if (@Mes = 6 ) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 5	AND FKIdAnio_SIS = @Anio)
	else if (@Mes = 7 ) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 6	AND FKIdAnio_SIS = @Anio)
	else if (@Mes = 8 ) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 7	AND FKIdAnio_SIS = @Anio)
	else if (@mes = 9 ) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 8	AND FKIdAnio_SIS = @Anio)
	else if (@Mes = 10) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 9	AND FKIdAnio_SIS = @Anio)
	else if (@Mes = 11) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 10	AND FKIdAnio_SIS = @Anio)
	else if (@Mes = 12) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 11	AND FKIdAnio_SIS = @Anio)
	else if (@Mes = 13) set @SaldoAnterior = (select SUM(SaldoFinal) from conta.SaldoInicialBalanzaComprobacion where FKIdMes_SIS = 12	AND FKIdAnio_SIS = @Anio)
																																						   
    
	declare @Saldofinal decimal(20,2) = (select top 1 abs(@SaldoAnterior) - (IMPORTE_HABER - IMPORTE_DEBE) 	
	FROM CONTA.CuentaContable  CC LEFT JOIN @Balanza T
		ON CC.PKIdCuentaContable = T.FKIdCuentaContable_CONTA
		Where CC.Activo = 1 
		AND (t.IMPORTE_DEBE + t.IMPORTE_HABER != 0.00) or (t.IMPORTE_ANTERIOR + t.IMPORTE_DEBE + t.IMPORTE_HABER + t.IMPORTE_TOTAL != 0.00)
	ORDER BY CC.Cuenta,CC.SubCuenta,CC.SubSubCuenta,CC.SubSubSubCuenta,CC.SubSubSubSubCuenta,CC.S5,CC.S6)
  
    declare @Deprec decimal(20,2) = (select 
     	t.IMPORTE_ANTERIOR
    FROM CONTA.CuentaContable  CC LEFT JOIN @Balanza T ON CC.PKIdCuentaContable = T.FKIdCuentaContable_CONTA
    Where CC.Activo = 1
    and CC.Cuenta+CC.SubCuenta+CC.SubSubCuenta+CC.SubSubSubCuenta+CC.SubSubSubSubCuenta+CC.S5+CC.S6 = '1260000000')
	-- Termina cursor

	declare @ActivosIntangibles decimal(20,2) = (select 
     	t.IMPORTE_ANTERIOR 
    FROM CONTA.CuentaContable  CC LEFT JOIN @Balanza T ON CC.PKIdCuentaContable = T.FKIdCuentaContable_CONTA
    Where CC.Activo = 1
    and CC.Cuenta+CC.SubCuenta+CC.SubSubCuenta+CC.SubSubSubCuenta+CC.SubSubSubSubCuenta+CC.S5+CC.S6 = '1250000000')

	declare @ActivosIntangiblesFinal decimal(20,2) = (select 
     	t.IMPORTE_TOTAL
    FROM CONTA.CuentaContable  CC LEFT JOIN @Balanza T ON CC.PKIdCuentaContable = T.FKIdCuentaContable_CONTA
    Where CC.Activo = 1
    and CC.Cuenta+CC.SubCuenta+CC.SubSubCuenta+CC.SubSubSubCuenta+CC.SubSubSubSubCuenta+CC.S5+CC.S6 = '1250000000')
		

	declare @BienesMuebles decimal(20,2) = (select 
     	t.IMPORTE_ANTERIOR  - @Deprec + @ActivosIntangibles
    FROM CONTA.CuentaContable  CC LEFT JOIN @Balanza T ON CC.PKIdCuentaContable = T.FKIdCuentaContable_CONTA
    Where CC.Activo = 1
    and CC.Cuenta+CC.SubCuenta+CC.SubSubCuenta+CC.SubSubSubCuenta+CC.SubSubSubSubCuenta+CC.S5+CC.S6 = '1240000000')

	declare @BienesMueblesFinal decimal(20,2) = (select 
     	@BienesMuebles + t.IMPORTE_DEBE - t.IMPORTE_HABER
    FROM CONTA.CuentaContable  CC LEFT JOIN @Balanza T ON CC.PKIdCuentaContable = T.FKIdCuentaContable_CONTA
    Where CC.Activo = 1
    and CC.Cuenta+CC.SubCuenta+CC.SubSubCuenta+CC.SubSubSubCuenta+CC.SubSubSubSubCuenta+CC.S5+CC.S6 = '1200000000')
	
--// 
	SELECT CC.PKIdCuentaContable 
		, CC.Cuenta
		, CC.SubCuenta
		, CC.SubSubCuenta
		, CC.SubSubSubCuenta
		, CC.SubSubSubSubCuenta
		, CC.S5
		, CC.S6
		, CC.Cuenta+CC.SubCuenta+CC.SubSubCuenta+CC.SubSubSubCuenta+CC.SubSubSubSubCuenta+CC.S5+CC.S6 as CtaFull
		, Descripcion = case when CC.s6                 != '0000'  then '            '+CC.Descripcion
						     when CC.S5                 != '0'	   then '         '+CC.Descripcion
						     when CC.SubSubSubSubCuenta != '0'	   then '       '+CC.Descripcion
						     when CC.SubSubSubCuenta    != '0'	   then '     '+CC.Descripcion
						     when CC.SubSubCuenta       != '0'	   then '   '+CC.Descripcion
						     when CC.SubCuenta          != '0'	   then ' '+CC.Descripcion else CC.Descripcion end
		, Fecha = CASE WHEN @Mes != 13 THEN [dbo].[FechaMesNumeroToFechaMesNombre](@FechaFin,1) ELSE 'Ajt' + cast(year(@FechaInicio) as varchar) END
		, cc.FKIdTipoCuenta_CONTA
		, IMPORTE_ANTERIOR = case when PKIdCuentaContable = 1 then abs(@SaldoAnterior) 
		                          when CC.Cuenta+CC.SubCuenta+CC.SubSubCuenta+CC.SubSubSubCuenta+CC.SubSubSubSubCuenta+CC.S5+CC.S6 = '1200000000' then @BienesMuebles else isnull(T.IMPORTE_ANTERIOR,0) end		
		, isnull(T.IMPORTE_DEBE,0)IMPORTE_DEBE
		, isnull(T.IMPORTE_HABER,0)IMPORTE_HABER
		, IMPORTE_TOTAL = case when PKIdCuentaContable = 1 then @Saldofinal
		                       when CC.Cuenta+CC.SubCuenta+CC.SubSubCuenta+CC.SubSubSubCuenta+CC.SubSubSubSubCuenta+CC.S5+CC.S6 = '1200000000'then @BienesMueblesFinal else isnull(T.IMPORTE_TOTAL,0) end

	INTO #BalanzaComprobacion
	FROM CONTA.CuentaContable  CC LEFT JOIN @Balanza T ON CC.PKIdCuentaContable = T.FKIdCuentaContable_CONTA
	Where CC.Activo = 1  --ROG20161104
	--AND (t.IMPORTE_DEBE + t.IMPORTE_HABER != 0.00) or (t.IMPORTE_ANTERIOR + t.IMPORTE_DEBE + t.IMPORTE_HABER + t.IMPORTE_TOTAL != 0.00)
	--AND CC.Cuenta != '8'
	ORDER BY CC.Cuenta,CC.SubCuenta,CC.SubSubCuenta,CC.SubSubSubCuenta,CC.SubSubSubSubCuenta,CC.S5,CC.S6

---EFM TEMPORAL DE BALANZA (sin salida de depuracion)
	
	--// Se crea la consulta que genera la Balanza.
	DECLARE @Miles DECIMAL(18, 2) = (select bc.IMPORTE_ANTERIOR from #BalanzaComprobacion bc WHERE BC.CtaFull = '1000000000')
	       ,@DosMil DECIMAL(18, 2) = (select bc.IMPORTE_ANTERIOR from #BalanzaComprobacion bc WHERE BC.CtaFull = '2000000000')
		   ,@TresMil DECIMAL(18, 2) = (select bc.IMPORTE_ANTERIOR from #BalanzaComprobacion bc WHERE BC.CtaFull = '3000000000')
		   ,@CuatroMil DECIMAL(18, 2) = (select bc.IMPORTE_ANTERIOR from #BalanzaComprobacion bc WHERE BC.CtaFull = '4000000000')
		   ,@CincoMil DECIMAL(18, 2) = (select bc.IMPORTE_ANTERIOR from #BalanzaComprobacion bc WHERE BC.CtaFull = '5000000000')


	DECLARE 
	--ACTIVO
			@1110000000_INICIAL DECIMAL(18 ,2) = (SELECT IMPORTE_ANTERIOR FROM #BalanzaComprobacion WHERE CtaFull = '1110000000')	--- EFECTIVO Y EQUIVALENTES
	       ,@1110000000_DEBE    DECIMAL(18 ,2) = (SELECT IMPORTE_DEBE FROM #BalanzaComprobacion WHERE CtaFull = '1110000000')		
	       ,@1110000000_HABER   DECIMAL(18 ,2) = (SELECT IMPORTE_HABER FROM #BalanzaComprobacion WHERE CtaFull = '1110000000')
	       ,@1110000000_FINAL   DECIMAL(18 ,2) = (SELECT IMPORTE_TOTAL FROM #BalanzaComprobacion WHERE CtaFull = '1110000000')
		   ,@1120000000_INICIAL DECIMAL(18 ,2) = (SELECT IMPORTE_ANTERIOR FROM #BalanzaComprobacion WHERE CtaFull = '1120000000')	--- DERECHOS A RECIBIR EFECTIVO O EQUIVALENTES
	       ,@1120000000_DEBE    DECIMAL(18 ,2) = (SELECT IMPORTE_DEBE FROM #BalanzaComprobacion WHERE CtaFull =  '1120000000')
	       ,@1120000000_HABER   DECIMAL(18 ,2) = (SELECT IMPORTE_HABER FROM #BalanzaComprobacion WHERE CtaFull = '1120000000')
	       ,@1120000000_FINAL   DECIMAL(18 ,2) = (SELECT IMPORTE_TOTAL FROM #BalanzaComprobacion WHERE CtaFull = '1120000000')
		   ,@1150000000_INICIAL DECIMAL(18 ,2) = (SELECT IMPORTE_ANTERIOR FROM #BalanzaComprobacion WHERE CtaFull = '1150000000')	--- ALMACENES
	       ,@1150000000_DEBE    DECIMAL(18 ,2) = (SELECT IMPORTE_DEBE FROM #BalanzaComprobacion WHERE CtaFull  = '1150000000')
	       ,@1150000000_HABER   DECIMAL(18 ,2) = (SELECT IMPORTE_HABER FROM #BalanzaComprobacion WHERE CtaFull = '1150000000')
	       ,@1150000000_FINAL   DECIMAL(18 ,2) = (SELECT IMPORTE_TOTAL FROM #BalanzaComprobacion WHERE CtaFull = '1150000000')

	-- ACTIVO NO CIRCULANTE   1200000000
		   ,@1240000000_INICIAL DECIMAL(18 ,2) = (SELECT IMPORTE_ANTERIOR FROM #BalanzaComprobacion WHERE CtaFull = '1240000000')	--- BIENES MUEBLES
	       ,@1240000000_DEBE    DECIMAL(18 ,2) = (SELECT IMPORTE_DEBE FROM #BalanzaComprobacion WHERE CtaFull  = '1240000000')
	       ,@1240000000_HABER   DECIMAL(18 ,2) = (SELECT IMPORTE_HABER FROM #BalanzaComprobacion WHERE CtaFull = '1240000000')
	       ,@1240000000_FINAL   DECIMAL(18 ,2) = (SELECT IMPORTE_TOTAL FROM #BalanzaComprobacion WHERE CtaFull = '1240000000')
		   ,@1250000000_INICIAL DECIMAL(18 ,2) = (SELECT IMPORTE_ANTERIOR FROM #BalanzaComprobacion WHERE CtaFull = '1250000000')	--- ACTIVOS INTANGIBLES
	       ,@1250000000_DEBE    DECIMAL(18 ,2) = (SELECT IMPORTE_DEBE FROM #BalanzaComprobacion WHERE CtaFull  = '1250000000')
	       ,@1250000000_HABER   DECIMAL(18 ,2) = (SELECT IMPORTE_HABER FROM #BalanzaComprobacion WHERE CtaFull = '1250000000')
	       ,@1250000000_FINAL   DECIMAL(18 ,2) = (SELECT IMPORTE_TOTAL FROM #BalanzaComprobacion WHERE CtaFull = '1250000000')
		   ,@1260000000_INICIAL DECIMAL(18 ,2) = (SELECT IMPORTE_ANTERIOR FROM #BalanzaComprobacion WHERE CtaFull = '1260000000')	---    DEPRECIACIÓN, DETERIORO Y AMORTIZACIÓN ACUMULADA DE BIENES
	       ,@1260000000_DEBE    DECIMAL(18 ,2) = (SELECT IMPORTE_DEBE FROM #BalanzaComprobacion WHERE CtaFull  = '1260000000')
	       ,@1260000000_HABER   DECIMAL(18 ,2) = (SELECT IMPORTE_HABER FROM #BalanzaComprobacion WHERE CtaFull = '1260000000')
	       ,@1260000000_FINAL   DECIMAL(18 ,2) = (SELECT IMPORTE_TOTAL FROM #BalanzaComprobacion WHERE CtaFull = '1260000000')

	--totales
	DECLARE @SubTotal_Inicial_Activo DECIMAL(18, 2) = @1110000000_INICIAL + @1120000000_INICIAL + @1150000000_INICIAL
	      , @SubTotal_Debe_Activo  DECIMAL(18, 2) = @1110000000_DEBE + @1120000000_DEBE + @1150000000_DEBE
		  , @SubTotal_Haber_Activo DECIMAL(18, 2) = @1110000000_HABER + @1120000000_HABER + @1150000000_HABER
		  , @Subtotal_Final_Activo DECIMAL(18, 2) = @1110000000_FINAL + @1120000000_FINAL + @1150000000_FINAL

	DECLARE @SubTotal_Inicial_Circulante DECIMAL(18, 2) = @1240000000_INICIAL + @1250000000_INICIAL - @1260000000_INICIAL
          , @SubTotal_Debe_Circulante  DECIMAL(18, 2) = @1240000000_DEBE + @1250000000_DEBE + @1260000000_DEBE
		  , @SubTotal_Haber_Circulante DECIMAL(18, 2) = @1240000000_HABER + @1250000000_HABER + @1260000000_HABER
		  , @SubTotal_Final_Circulante DECIMAL(18, 2) = @1240000000_FINAL + @1250000000_FINAL - @1260000000_FINAL
	
	DECLARE @Total_Inicial DECIMAL(18, 2) = @SubTotal_Inicial_Activo + @SubTotal_Inicial_Circulante
	      , @Total_Debe  DECIMAL(18, 2) = @SubTotal_Debe_Activo + @SubTotal_Debe_Circulante
	      , @Total_Haber DECIMAL(18, 2) = @SubTotal_Haber_Activo + @SubTotal_Haber_Circulante
	      , @Total_Final DECIMAL(18, 2) = @Subtotal_Final_Activo + @SubTotal_Final_Circulante

	--Variacion
	DECLARE  @V_1110000000 DECIMAL(18, 2) = @1110000000_INICIAL - @1110000000_FINAL
	       , @V_1120000000 DECIMAL(18, 2) = @1120000000_INICIAL - @1120000000_FINAL
	       , @V_1150000000 DECIMAL(18, 2) = @1150000000_INICIAL - @1150000000_FINAL
		   , @v_SubTotalActivo DECIMAL(18, 2) = @SubTotal_Inicial_Activo - @Subtotal_Final_Activo

	DECLARE  @V_1240000000 DECIMAL(18, 2) = @1240000000_INICIAL - @1240000000_FINAL
			,@V_1250000000 DECIMAL(18, 2) = @1250000000_INICIAL - @1250000000_FINAL
			,@V_1260000000 DECIMAL(18, 2) = @1260000000_INICIAL - @1260000000_FINAL
			,@V_SubTotalCirculante DECIMAL(18, 2) = @SubTotal_Inicial_Circulante - @SubTotal_Final_Circulante
			,@v_Total DECIMAL(18, 2) = @Total_Inicial - @Total_Final

	DECLARE @MesInicio NVARCHAR(50) = CASE WHEN MONTH(@FechaFin) = 1 THEN 'ENERO'
										   WHEN MONTH(@FechaFin) = 2 THEN 'FEBRERO'
										   WHEN MONTH(@FechaFin) = 3 THEN 'MARZO'
										   WHEN MONTH(@FechaFin) = 4 THEN 'ABRIL'
										   WHEN MONTH(@FechaFin) = 5 THEN 'MAYO'
										   WHEN MONTH(@FechaFin) = 6 THEN 'JUNIO'
										   WHEN MONTH(@FechaFin) = 7 THEN 'JULIO'
										   WHEN MONTH(@FechaFin) = 8 THEN 'AGOSTO'
										   WHEN MONTH(@FechaFin) = 9 THEN 'SEPTIEMBRE'
										   WHEN MONTH(@FechaFin) = 10 THEN 'OCTUBRE'
										   WHEN MONTH(@FechaFin) = 11 THEN 'NOVIEMBRE'
										   WHEN MONTH(@FechaFin) = 12 THEN 'DICIEMBRE'
									  END;
	--SELECT  CAST(DAY(@FechaFin) AS VARCHAR) + ' DE ' + @MesInicio + ' DEL ' + CAST(YEAR(@FechaFin) AS VARCHAR) AS Fecha
	--      ,FORMAT(ROUND(@1110000000_INICIAL, -2),'N','EN-US') AS R_1110000000_INICIAL
	--      ,FORMAT(ROUND(@1110000000_DEBE, -2),'N','EN-US')	  AS R_1110000000_DEBE
	--	  ,FORMAT(ROUND(@1110000000_HABER, -2),'N','EN-US')	  AS R_1110000000_HABER
	--	  ,FORMAT(ROUND(@1110000000_FINAL, -2),'N','EN-US')	  AS R_1110000000_FINAL
	--	  ,CASE WHEN @V_1110000000 < 0 THEN '(' + FORMAT(ROUND(@V_1110000000 * -1, -2),'N','EN-US') + ')' ELSE FORMAT(ROUND(@V_1110000000, -2),'N','EN-US') END	AS R_V_1110000000
	--	  ,FORMAT(ROUND(@1120000000_INICIAL, -2),'N','EN-US') AS R_1120000000_INICIAL
	--	  ,FORMAT(ROUND(@1120000000_DEBE, -2),'N','EN-US')	  AS R_1120000000_DEBE
	--	  ,FORMAT(ROUND(@1120000000_HABER, -2),'N','EN-US')	  AS R_1120000000_HABER
	--	  ,FORMAT(ROUND(@1120000000_FINAL, -2),'N','EN-US')	  AS R_1120000000_FINAL
	--	  ,CASE WHEN @V_1120000000 < 0 THEN '('+FORMAT(ROUND(@V_1120000000 * -1, -2),'N','EN-US') +')' ELSE FORMAT(ROUND(@V_1120000000, -2),'N','EN-US') END	AS R_V_1120000000
	--	  ,FORMAT(ROUND(@1150000000_INICIAL, -2),'N','EN-US') AS R_1150000000_INICIAL
	--	  ,FORMAT(ROUND(@1150000000_DEBE, -2),'N','EN-US')	  AS R_1150000000_DEBE
	--	  ,FORMAT(ROUND(@1150000000_HABER, -2),'N','EN-US')	  AS R_1150000000_HABER
	--	  ,FORMAT(ROUND(@1150000000_FINAL, -2),'N','EN-US')	  AS R_1150000000_FINAL
	--	  ,CASE WHEN @V_1150000000 < 0 THEN '('+FORMAT(ROUND(@V_1150000000 * -1, -2),'N','EN-US') +')' ELSE FORMAT(ROUND(@V_1150000000, -2),'N','EN-US') END	AS R_V_1150000000
	--	  ,FORMAT(ROUND(@1240000000_INICIAL, -2),'N','EN-US') AS R_1240000000_INICIAL
	--	  ,FORMAT(ROUND(@1240000000_DEBE, -2),'N','EN-US')	  AS R_1240000000_DEBE
	--	  ,FORMAT(ROUND(@1240000000_HABER, -2),'N','EN-US')	  AS R_1240000000_HABER
	--	  ,FORMAT(ROUND(@1240000000_FINAL, -2),'N','EN-US')	  AS R_1240000000_FINAL
	--	  ,CASE WHEN @V_1240000000 < 0 THEN '('+FORMAT(ROUND(@V_1240000000 * -1, -2),'N','EN-US') +')' ELSE FORMAT(ROUND(@V_1240000000, -2),'N','EN-US')	END	AS R_V_1240000000
	--	  ,FORMAT(ROUND(@1250000000_INICIAL, -2),'N','EN-US') AS R_1250000000_INICIAL
	--	  ,FORMAT(ROUND(@1250000000_DEBE, -2),'N','EN-US')	  AS R_1250000000_DEBE
	--	  ,FORMAT(ROUND(@1250000000_HABER, -2),'N','EN-US')	  AS R_1250000000_HABER
	--	  ,FORMAT(ROUND(@1250000000_FINAL, -2),'N','EN-US')	  AS R_1250000000_FINAL
	--	  ,CASE WHEN @V_1250000000 < 0 THEN  '('+FORMAT(ROUND(@V_1250000000 * -1, -2),'N','EN-US') +')' ELSE FORMAT(ROUND(@V_1250000000, -2),'N','EN-US') END AS R_V_1250000000
	--	  ,'(' + FORMAT(ROUND(@1260000000_INICIAL, -2),'N','EN-US') + ')' AS R_1260000000_INICIAL
	--	  ,FORMAT(ROUND(@1260000000_DEBE, -2),'N','EN-US')	   AS R_1260000000_DEBE
	--	  ,FORMAT(ROUND(@1260000000_HABER, -2),'N','EN-US')	   AS R_1260000000_HABER
	--	  ,'(' + FORMAT(ROUND(@1260000000_FINAL, -2),'N','EN-US') + ')' AS R_1260000000_FINAL
	--	  ,CASE WHEN @V_1260000000 < 0 THEN '('+FORMAT(ROUND(@V_1260000000 * -1, -2),'N','EN-US')+')' ELSE FORMAT(ROUND(@V_1260000000, -2),'N','EN-US') END AS R_V_1260000000
	--	  ,FORMAT(ROUND(@SubTotal_Inicial_Activo, -2),'N','EN-US') AS R_SubTotal_Inicial_Activo
	--	  ,FORMAT(ROUND(@SubTotal_Debe_Activo, -2),'N','EN-US')	   AS R_SubTotal_Debe_Activo
	--	  ,FORMAT(ROUND(@SubTotal_Haber_Activo, -2),'N','EN-US')   AS R_SubTotal_Haber_Activo
	--	  ,FORMAT(ROUND(@Subtotal_Final_Activo, -2),'N','EN-US')   AS R_Subtotal_Final_Activo
	--	  ,FORMAT(ROUND(@SubTotal_Inicial_Circulante, -2),'N','EN-US') AS R_SubTotal_Inicial_Circulante
	--	  ,FORMAT(ROUND(@SubTotal_Debe_Circulante, -2),'N','EN-US')	   AS R_SubTotal_Debe_Circulante
	--	  ,FORMAT(ROUND(@SubTotal_Haber_Circulante, -2),'N','EN-US')   AS R_SubTotal_Haber_Circulante
	--	  ,FORMAT(ROUND(@SubTotal_Final_Circulante, -2),'N','EN-US')   AS R_SubTotal_Final_Circulante
	--	  ,FORMAT(ROUND(@Total_Inicial, -2),'N','EN-US')	AS R_Total_Inicial
	--	  ,FORMAT(ROUND(@Total_Debe, -2),'N','EN-US')		AS R_Total_Debe
	--	  ,FORMAT(ROUND(@Total_Haber, -2),'N','EN-US')		AS R_Total_Haber
	--	  ,FORMAT(ROUND(@Total_Final, -2),'N','EN-US')		AS R_Total_Final
	--	  ,CASE WHEN @v_SubTotalActivo < 0 THEN '('+FORMAT(ROUND(@v_SubTotalActivo * -1, -2),'N','EN-US')+')' ELSE FORMAT(ROUND(@v_SubTotalActivo, -2),'N','EN-US') END AS R_V_SubTotalActivo 
	--	  ,CASE WHEN @V_SubTotalCirculante < 0 THEN '('+FORMAT(ROUND(@V_SubTotalCirculante * -1, -2),'N','EN-US')+')' ELSE FORMAT(ROUND(@V_SubTotalCirculante, -2),'N','EN-US') END AS R_V_SubTotalCirculante
	--	  ,CASE WHEN @v_Total < 0 THEN FORMAT(ROUND(@v_Total * -1, -2),'N','EN-US') ELSE FORMAT(ROUND(@v_Total, -2),'N','EN-US') END AS R_v_Total
	--INTO #TMP

	SELECT  CAST(DAY(@FechaFin) AS VARCHAR) + ' DE ' + @MesInicio + ' DEL ' + CAST(YEAR(@FechaFin) AS VARCHAR) AS Fecha
	      ,FORMAT(ROUND(@1110000000_INICIAL, 0),'N','EN-US') AS R_1110000000_INICIAL
	      ,FORMAT(ROUND(@1110000000_DEBE, 0),'N','EN-US')	  AS R_1110000000_DEBE
		  ,FORMAT(ROUND(@1110000000_HABER, 0),'N','EN-US')	  AS R_1110000000_HABER
		  ,FORMAT(ROUND(@1110000000_FINAL, 0),'N','EN-US')	  AS R_1110000000_FINAL
		  ,CASE WHEN @V_1110000000 < 0 THEN '(' + FORMAT(ROUND(@V_1110000000 * -1, 0),'N','EN-US') + ')' ELSE FORMAT(ROUND(@V_1110000000, 0),'N','EN-US') END	AS R_V_1110000000
		  ,FORMAT(ROUND(@1120000000_INICIAL, 0),'N','EN-US') AS R_1120000000_INICIAL
		  ,FORMAT(ROUND(@1120000000_DEBE, 0),'N','EN-US')	  AS R_1120000000_DEBE
		  ,FORMAT(ROUND(@1120000000_HABER, 0),'N','EN-US')	  AS R_1120000000_HABER
		  ,FORMAT(ROUND(@1120000000_FINAL, 0),'N','EN-US')	  AS R_1120000000_FINAL
		  ,CASE WHEN @V_1120000000 < 0 THEN '('+FORMAT(ROUND(@V_1120000000 * -1, 0),'N','EN-US') +')' ELSE FORMAT(ROUND(@V_1120000000, 0),'N','EN-US') END	AS R_V_1120000000
		  ,FORMAT(ROUND(@1150000000_INICIAL, 0),'N','EN-US') AS R_1150000000_INICIAL
		  ,FORMAT(ROUND(@1150000000_DEBE, 0),'N','EN-US')	  AS R_1150000000_DEBE
		  ,FORMAT(ROUND(@1150000000_HABER, 0),'N','EN-US')	  AS R_1150000000_HABER
		  ,FORMAT(ROUND(@1150000000_FINAL, 0),'N','EN-US')	  AS R_1150000000_FINAL
		  ,CASE WHEN @V_1150000000 < 0 THEN '('+FORMAT(ROUND(@V_1150000000 * -1, 0),'N','EN-US') +')' ELSE FORMAT(ROUND(@V_1150000000, 0),'N','EN-US') END	AS R_V_1150000000
		  ,FORMAT(ROUND(@1240000000_INICIAL, 0),'N','EN-US') AS R_1240000000_INICIAL
		  ,FORMAT(ROUND(@1240000000_DEBE, 0),'N','EN-US')	  AS R_1240000000_DEBE
		  ,FORMAT(ROUND(@1240000000_HABER, 0),'N','EN-US')	  AS R_1240000000_HABER
		  ,FORMAT(ROUND(@1240000000_FINAL, 0),'N','EN-US')	  AS R_1240000000_FINAL
		  ,CASE WHEN @V_1240000000 < 0 THEN '('+FORMAT(ROUND(@V_1240000000 * -1, 0),'N','EN-US') +')' ELSE FORMAT(ROUND(@V_1240000000, 0),'N','EN-US')	END	AS R_V_1240000000
		  ,FORMAT(ROUND(@1250000000_INICIAL, 0),'N','EN-US') AS R_1250000000_INICIAL
		  ,FORMAT(ROUND(@1250000000_DEBE, 0),'N','EN-US')	  AS R_1250000000_DEBE
		  ,FORMAT(ROUND(@1250000000_HABER, 0),'N','EN-US')	  AS R_1250000000_HABER
		  ,FORMAT(ROUND(@1250000000_FINAL, 0),'N','EN-US')	  AS R_1250000000_FINAL
		  ,CASE WHEN @V_1250000000 < 0 THEN  '('+FORMAT(ROUND(@V_1250000000 * -1, 0),'N','EN-US') +')' ELSE FORMAT(ROUND(@V_1250000000, 0),'N','EN-US') END AS R_V_1250000000
		  ,'(' + FORMAT(ROUND(@1260000000_INICIAL, 0),'N','EN-US') + ')' AS R_1260000000_INICIAL
		  ,FORMAT(ROUND(@1260000000_DEBE, 0),'N','EN-US')	   AS R_1260000000_DEBE
		  ,FORMAT(ROUND(@1260000000_HABER, 0),'N','EN-US')	   AS R_1260000000_HABER
		  ,'(' + FORMAT(ROUND(@1260000000_FINAL, 0),'N','EN-US') + ')' AS R_1260000000_FINAL
		  ,CASE WHEN @V_1260000000 < 0 THEN '('+FORMAT(ROUND(@V_1260000000 * -1, 0),'N','EN-US')+')' ELSE FORMAT(ROUND(@V_1260000000, 0),'N','EN-US') END AS R_V_1260000000
		  ,FORMAT(ROUND(@SubTotal_Inicial_Activo, 0),'N','EN-US') AS R_SubTotal_Inicial_Activo
		  ,FORMAT(ROUND(@SubTotal_Debe_Activo, 0),'N','EN-US')	   AS R_SubTotal_Debe_Activo
		  ,FORMAT(ROUND(@SubTotal_Haber_Activo, 0),'N','EN-US')   AS R_SubTotal_Haber_Activo
		  ,FORMAT(ROUND(@Subtotal_Final_Activo, 0),'N','EN-US')   AS R_Subtotal_Final_Activo
		  ,FORMAT(ROUND(@SubTotal_Inicial_Circulante, 0),'N','EN-US') AS R_SubTotal_Inicial_Circulante
		  ,FORMAT(ROUND(@SubTotal_Debe_Circulante, 0),'N','EN-US')	   AS R_SubTotal_Debe_Circulante
		  ,FORMAT(ROUND(@SubTotal_Haber_Circulante, 0),'N','EN-US')   AS R_SubTotal_Haber_Circulante
		  ,FORMAT(ROUND(@SubTotal_Final_Circulante, 0),'N','EN-US')   AS R_SubTotal_Final_Circulante
		  ,FORMAT(ROUND(@Total_Inicial, 0),'N','EN-US')	AS R_Total_Inicial
		  ,FORMAT(ROUND(@Total_Debe, 0),'N','EN-US')		AS R_Total_Debe
		  ,FORMAT(ROUND(@Total_Haber, 0),'N','EN-US')		AS R_Total_Haber
		  ,FORMAT(ROUND(@Total_Final, 0),'N','EN-US')		AS R_Total_Final
		  ,CASE WHEN @v_SubTotalActivo < 0 THEN '('+FORMAT(ROUND(@v_SubTotalActivo * -1, 0),'N','EN-US')+')' ELSE FORMAT(ROUND(@v_SubTotalActivo, 0),'N','EN-US') END AS R_V_SubTotalActivo 
		  ,CASE WHEN @V_SubTotalCirculante < 0 THEN '('+FORMAT(ROUND(@V_SubTotalCirculante * -1, 0),'N','EN-US')+')' ELSE FORMAT(ROUND(@V_SubTotalCirculante, 0),'N','EN-US') END AS R_V_SubTotalCirculante
		  ,CASE WHEN @v_Total < 0 THEN FORMAT(ROUND(@v_Total * -1, 0),'N','EN-US') ELSE FORMAT(ROUND(@v_Total, 0),'N','EN-US') END AS R_v_Total
	INTO #TMP



--// insert a tabla saldofinales

	SELECT
		Fecha
		,REPLACE(R_1110000000_INICIAL,'00.00','') AS R_1110000000_INICIAL
		,REPLACE(R_1110000000_DEBE,'00.00','') AS R_1110000000_DEBE
		,REPLACE(R_1110000000_HABER,'00.00','') AS R_1110000000_HABER
		,REPLACE(R_1110000000_FINAL,'00.00','') AS R_1110000000_FINAL
		,REPLACE(R_V_1110000000,'00.00','') AS R_V_1110000000
		,REPLACE(R_1120000000_INICIAL,'00.00','') AS R_1120000000_INICIAL
		,REPLACE(R_1120000000_DEBE,'00.00','') AS R_1120000000_DEBE
		,REPLACE(R_1120000000_HABER,'00.00','') AS R_1120000000_HABER
		,REPLACE(R_1120000000_FINAL,'00.00','') AS R_1120000000_FINAL
		,REPLACE(R_V_1120000000,'00.00','') AS R_V_1120000000
		,REPLACE(R_1150000000_INICIAL,'00.00','') AS R_1150000000_INICIAL
		,REPLACE(R_1150000000_DEBE,'00.00','') AS R_1150000000_DEBE
		,REPLACE(R_1150000000_HABER,'00.00','') AS R_1150000000_HABER
		,REPLACE(R_1150000000_FINAL,'00.00','') AS R_1150000000_FINAL
		,REPLACE(R_V_1150000000,'00.00','') AS R_V_1150000000
		,REPLACE(R_1240000000_INICIAL,'00.00','') AS R_1240000000_INICIAL
		,REPLACE(R_1240000000_DEBE,'00.00','') AS R_1240000000_DEBE
		,REPLACE(R_1240000000_HABER,'00.00','') AS R_1240000000_HABER
		,REPLACE(R_1240000000_FINAL,'00.00','') AS R_1240000000_FINAL
		,REPLACE(R_V_1240000000,'00.00','') AS R_V_1240000000
		,REPLACE(R_1250000000_INICIAL,'00.00','') AS R_1250000000_INICIAL
		,REPLACE(R_1250000000_DEBE,'00.00','') AS R_1250000000_DEBE
		,REPLACE(R_1250000000_HABER,'00.00','') AS R_1250000000_HABER
		,REPLACE(R_1250000000_FINAL,'00.00','') AS R_1250000000_FINAL
		,REPLACE(R_V_1250000000,'00.00','') AS R_V_1250000000
		,REPLACE(R_1260000000_INICIAL,'00.00','') AS R_1260000000_INICIAL
		,REPLACE(R_1260000000_DEBE,'00.00','') AS R_1260000000_DEBE
		,REPLACE(R_1260000000_HABER,'00.00','') AS R_1260000000_HABER
		,REPLACE(R_1260000000_FINAL,'00.00','') AS R_1260000000_FINAL
		,REPLACE(R_V_1260000000,'00.00','') AS R_V_1260000000
		,REPLACE(R_SubTotal_Inicial_Activo,'00.00','') AS R_SubTotal_Inicial_Activo
		,REPLACE(R_SubTotal_Debe_Activo,'00.00','') AS R_SubTotal_Debe_Activo
		,REPLACE(R_SubTotal_Haber_Activo,'00.00','') AS R_SubTotal_Haber_Activo
		,REPLACE(R_Subtotal_Final_Activo,'00.00','') AS R_Subtotal_Final_Activo
		,REPLACE(R_SubTotal_Inicial_Circulante,'00.00','') AS R_SubTotal_Inicial_Circulante
		,REPLACE(R_SubTotal_Debe_Circulante,'00.00','') AS R_SubTotal_Debe_Circulante
		,REPLACE(R_SubTotal_Haber_Circulante,'00.00','') AS R_SubTotal_Haber_Circulante
		,REPLACE(R_SubTotal_Final_Circulante,'00.00','') AS R_SubTotal_Final_Circulante
		,REPLACE(R_Total_Inicial,'00.00','') AS R_Total_Inicial
		,REPLACE(R_Total_Debe,'00.00','') AS R_Total_Debe
		,REPLACE(R_Total_Haber,'00.00','') AS R_Total_Haber
		,REPLACE(R_Total_Final,'00.00','') AS R_Total_Final
		,REPLACE(R_V_SubTotalActivo,'00.00','') AS R_V_SubTotalActivo
		,REPLACE(R_V_SubTotalCirculante,'00.00','') AS R_V_SubTotalCirculante
		,REPLACE(R_v_Total,'00.00','') AS R_v_Total
	FROM #TMP
--drops
DROP TABLE #SaldoAnt,#SaldoAnt1, #Cargos, #Abonos, #AuxConta, #BalanzaComprobacion, #TMP
END
GO
CREATE OR ALTER VIEW [CONTA].[VW_CUENTAS_LibroMayor]
AS
SELECT cc.Pk_IdCuenta,
       cc.NivelCuenta,
       cc.ClaveOrd,
       cc.ClaveNombre,
       cc.Nombre,
       po.FechaPoliza,
       YEAR(po.FechaPoliza) AS AnioPoliza,
       UPPER(FORMAT(po.FechaPoliza, 'MMMM', 'es-MX')) AS MesPoliza
FROM [CONTA].[Vw_Cuentas] cc
JOIN (
    SELECT dp.FKIdCuentaContable_CONTA, p.FechaPoliza
    FROM CONTA.Vw_PolizaContabilizacion p 
    INNER JOIN CONTA.Vw_DetalleContabilizacion dp  ON p.PKIdPoliza = dp.FKIdPoliza_CONTA
    WHERE p.Activo = 1 AND dp.Activo = 1
) po ON po.FKIdCuentaContable_CONTA = cc.Pk_IdCuenta;
GO
