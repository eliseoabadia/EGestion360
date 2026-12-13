--exec [CONTA].[SPR_Get_Balanza] '2024-01-01','2024-01-31',2,1,0


CREATE   PROCEDURE [CONTA].[SPR_Get_Balanza]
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
FROM CONTA.Poliza cp
JOIN CONTA.PolizaDetalle cdp ON cdp.FKIdPoliza_CONTA = cp.PKIdPoliza  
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
