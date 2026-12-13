CREATE VIEW [CONTA].[VW_CUENTAS_LibroMayor]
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
    FROM [CONTA].[Poliza] p 
    INNER JOIN [CONTA].[PolizaDetalle] dp  ON p.PKIdPoliza = dp.FKIdPoliza_CONTA
    WHERE p.Activo = 1 AND dp.Activo = 1
) po ON po.FKIdCuentaContable_CONTA = cc.Pk_IdCuenta;
