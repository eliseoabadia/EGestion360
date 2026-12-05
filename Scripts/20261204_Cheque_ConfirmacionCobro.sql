-- Desarrollo GestionEmpresarial. Adición compatible; no altera pólizas ni cobros históricos.
SET XACT_ABORT ON;
BEGIN TRANSACTION;
IF COL_LENGTH('PRES.Cheque','FechaCobro') IS NULL
    ALTER TABLE PRES.Cheque ADD FechaCobro date NULL;
IF COL_LENGTH('PRES.Cheque','ReferenciaCobro') IS NULL
    ALTER TABLE PRES.Cheque ADD ReferenciaCobro nvarchar(200) NULL;
IF COL_LENGTH('PRES.Cheque','FechaConfirmacionCobro') IS NULL
    ALTER TABLE PRES.Cheque ADD FechaConfirmacionCobro datetime2(7) NULL;
IF COL_LENGTH('PRES.Cheque','UsuarioConfirmacionCobro') IS NULL
    ALTER TABLE PRES.Cheque ADD UsuarioConfirmacionCobro int NULL;
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id=OBJECT_ID('PRES.Cheque') AND name='FechaCobro' AND TYPE_NAME(system_type_id)='date')
    THROW 51000, 'FechaCobro tiene una estructura incompatible.', 1;
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id=OBJECT_ID('PRES.Cheque') AND name='ReferenciaCobro' AND TYPE_NAME(system_type_id)='nvarchar' AND max_length=400)
    THROW 51000, 'ReferenciaCobro tiene una estructura incompatible.', 1;
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id=OBJECT_ID('PRES.Cheque') AND name='FechaConfirmacionCobro' AND TYPE_NAME(system_type_id)='datetime2')
    THROW 51000, 'FechaConfirmacionCobro tiene una estructura incompatible.', 1;
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id=OBJECT_ID('PRES.Cheque') AND name='UsuarioConfirmacionCobro' AND TYPE_NAME(system_type_id)='int')
    THROW 51000, 'UsuarioConfirmacionCobro tiene una estructura incompatible.', 1;
COMMIT;
GO
-- Recuperar esta versión no requiere eliminar columnas: son anulables y la versión previa las ignora.
