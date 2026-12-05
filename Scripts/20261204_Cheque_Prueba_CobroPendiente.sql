-- Corrección reversible EXCLUSIVA del cheque de prueba creado en este chat.
-- No se confirma cobro ni se modifica la póliza PAG ni la CLC pagada.
SET XACT_ABORT ON;
BEGIN TRANSACTION;
DECLARE @Cambio TABLE (Id int, EstadoAnterior int, EstadoNuevo int, ModificacionAnterior datetime2, UsuarioAnterior int);
IF EXISTS (SELECT 1 FROM PRES.Cheque WHERE PKIdCheque=1012 AND
    (FKIdEmpresa_SIS<>1 OR NumeroCheque<>'HP261204-PAG01' OR FKIdPoliza_CONTA<>4038))
    THROW 51000, 'La identidad del cheque no corresponde a la prueba autorizada.', 1;
UPDATE PRES.Cheque SET Estatus=1, FechaModificacion=SYSDATETIME(), UsuarioModificacion=1
OUTPUT deleted.PKIdCheque, deleted.Estatus AS EstadoAnterior, inserted.Estatus AS EstadoNuevo,
    deleted.FechaModificacion AS ModificacionAnterior, deleted.UsuarioModificacion AS UsuarioAnterior
INTO @Cambio
WHERE PKIdCheque=1012 AND FKIdEmpresa_SIS=1 AND NumeroCheque='HP261204-PAG01'
    AND FKIdPoliza_CONTA=4038 AND Estatus=3 AND ReferenciaCobro IS NULL
    AND FechaCobro IS NULL AND FechaConfirmacionCobro IS NULL AND UsuarioConfirmacionCobro IS NULL
    AND Concepto LIKE 'PRUEBA LOCAL%';
SELECT * FROM @Cambio;
COMMIT;
