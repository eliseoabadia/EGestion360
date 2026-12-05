-- Solo reversión del ajuste de prueba. No restaura ni crea comprobación bancaria.
SET XACT_ABORT ON;
BEGIN TRANSACTION;
UPDATE PRES.Cheque SET Estatus=3, FechaModificacion=SYSDATETIME(), UsuarioModificacion=1
WHERE PKIdCheque=1012 AND FKIdEmpresa_SIS=1 AND NumeroCheque='HP261204-PAG01'
    AND FKIdPoliza_CONTA=4038 AND Estatus=1 AND FechaConfirmacionCobro IS NULL
    AND Concepto LIKE 'PRUEBA LOCAL%';
COMMIT;
