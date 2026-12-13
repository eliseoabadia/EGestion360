CREATE   PROCEDURE [CONTA].[SPR_EstadoAnaliticoActivo_DevEx]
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
	FROM CONTA.CuentaContable CC INNER JOIN CONTA.PolizaDetalle DP ON CC.PKIdCuentaContable = DP.FKIdCuentaContable_CONTA 
	                           INNER JOIN conta.Poliza P         ON DP.FKIdPoliza_CONTA = P.PKIdPoliza 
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
						from CONTA.CuentaContable CC inner join CONTA.PolizaDetalle DP  on CC.PKIdCuentaContable = DP.FKIdCuentaContable_CONTA 
												   inner join conta.Poliza P          on DP.FKIdPoliza_CONTA = P.PKIdPoliza 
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
						from CONTA.CuentaContable CC inner join CONTA.PolizaDetalle DP  on CC.PKIdCuentaContable = DP.FKIdCuentaContable_CONTA 
												   inner join conta.Poliza P          on DP.FKIdPoliza_CONTA = P.PKIdPoliza 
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
