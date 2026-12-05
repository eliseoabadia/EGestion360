-- Corrección reversible: localizado y resguardado son estados independientes.
-- No modifica bienes existentes. Respaldo previo en doc/ManualFlujoIntegralHappyPath/sp_bien_original.txt.
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
SET XACT_ABORT ON;
BEGIN TRANSACTION;
DECLARE @definition nvarchar(max) = OBJECT_DEFINITION(OBJECT_ID(N'ALMA.SP_MantenimientoBien'));
DECLARE @old nvarchar(200) = N'CASE WHEN @ResguardoObjetivo IS NULL THEN ISNULL(@Localizado, 0) ELSE 1 END';
DECLARE @new nvarchar(200) = N'CASE WHEN @ResguardoObjetivo IS NULL THEN 0 ELSE 1 END';
IF @definition IS NULL THROW 51000, 'No se pudo leer el procedimiento de bienes.', 1;
IF CHARINDEX(@old, @definition) > 0
BEGIN
    SET @definition = REPLACE(@definition, @old, @new);
END
ELSE IF CHARINDEX(@new, @definition) = 0
    THROW 51000, 'El procedimiento difiere de la versión revisada.', 1;
DECLARE @procedurePosition int = CHARINDEX(N'PROCEDURE', UPPER(@definition));
IF @procedurePosition = 0 THROW 51000, 'Definición de procedimiento no reconocida.', 1;
SET @definition = N'ALTER ' + SUBSTRING(@definition, @procedurePosition, LEN(@definition));
EXEC sys.sp_executesql @definition;
COMMIT;
