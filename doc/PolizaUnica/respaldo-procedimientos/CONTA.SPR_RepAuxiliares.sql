/*
select * from sis.Pantalla where Nombre like '%auxili%'
~/ReporteAuxConta
exec [CONTA].[SPR_RepAuxiliares] '2024-01-01', '2024-01-30', 259568
*/
CREATE   PROCEDURE [CONTA].[SPR_RepAuxiliares]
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
        (SELECT SUM(ImporteDebe) FROM CONTA.PolizaDetalle dp 
         INNER JOIN CONTA.Poliza p ON dp.FKIdPoliza_CONTA = p.PKIdPoliza 
         WHERE p.FechaPoliza BETWEEN @p_FechaInicio AND @p_FechaFin
         AND dp.FKIdCuentaContable_CONTA = @p_Fk_ICuentaContable) AS totalCargos,
        (SELECT SUM(ImporteHaber) FROM CONTA.PolizaDetalle dp 
         INNER JOIN CONTA.Poliza p ON dp.FKIdPoliza_CONTA = p.PKIdPoliza 
         WHERE p.FechaPoliza BETWEEN @p_FechaInicio AND @p_FechaFin
         AND dp.FKIdCuentaContable_CONTA = @p_Fk_ICuentaContable) AS totalAbonos
    FROM CONTA.PolizaDetalle dp 
    INNER JOIN CONTA.Poliza p ON dp.FKIdPoliza_CONTA = p.PKIdPoliza 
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
