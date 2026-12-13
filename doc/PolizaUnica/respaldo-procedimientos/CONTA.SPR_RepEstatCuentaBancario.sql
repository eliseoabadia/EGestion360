-- exec [CONTA].[SPR_RepEstatCuentaBancario] '2024-01-01', '2024-01-30', 259568
CREATE   PROCEDURE [CONTA].[SPR_RepEstatCuentaBancario]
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
	FROM CONTA.PolizaDetalle dp 
		INNER JOIN CONTA.Poliza p ON dp.FKIdPoliza_CONTA = p.PKIdPoliza 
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
