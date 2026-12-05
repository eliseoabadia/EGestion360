-- Vínculo explícito de la póliza de cierre; conserva la póliza original de compromiso.
SET XACT_ABORT ON;
BEGIN TRANSACTION;
IF COL_LENGTH('PRES.Contrato','FKIdPolizaLiberacion_CONTA') IS NULL
    ALTER TABLE PRES.Contrato ADD FKIdPolizaLiberacion_CONTA int NULL;
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id=OBJECT_ID('PRES.Contrato')
    AND name='FKIdPolizaLiberacion_CONTA' AND TYPE_NAME(system_type_id)='int' AND is_nullable=1)
    THROW 51000, 'La columna de póliza de liberación tiene estructura incompatible.', 1;
COMMIT;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name='FK_Contrato_PolizaLiberacion')
    ALTER TABLE PRES.Contrato WITH CHECK ADD CONSTRAINT FK_Contrato_PolizaLiberacion
        FOREIGN KEY (FKIdPolizaLiberacion_CONTA) REFERENCES CONTA.Poliza(PKIdPoliza);
-- Recuperación de la aplicación anterior: conservar esta columna anulable y los vínculos registrados.
