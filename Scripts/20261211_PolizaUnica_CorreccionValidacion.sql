:on error exit
/* Correccion de diagnostico de reversa. No migra ni modifica documentos. */
SET XACT_ABORT ON;
IF OBJECT_ID('CONTA.PolizaEtapa','U') IS NULL
    THROW 51100,'Debe instalar primero la poliza unica por requisicion.',1;
BEGIN TRANSACTION;
GO
:r Scripts/20261210_PolizaUnica_Generadores.sql
GO
COMMIT TRANSACTION;
GO
