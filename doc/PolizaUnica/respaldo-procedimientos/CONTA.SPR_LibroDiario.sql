--exec [CONTA].[SPR_LibroDiario] '2025-09-24','2025-09-24'

CREATE   PROCEDURE [CONTA].[SPR_LibroDiario]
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
FROM CONTA.Poliza cp
JOIN CONTA.PolizaDetalle cdp ON cp.PKIdPoliza = cdp.FKIdPoliza_CONTA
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
