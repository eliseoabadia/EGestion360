SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
DECLARE @tipo int, @area int, @resguardo int, @id int;
SELECT @tipo=FKIdTipoBien_ALMA,@area=FKIdArea_SIS FROM ALMA.Bien WHERE PKIdBien=18296 AND Descripcion=N'HP261202-RES01 Silla de prueba';
SELECT @resguardo=PKIdResguardo FROM ALMA.Resguardo WHERE Folio=N'RES-2026-00003' AND FKIdEmpresa_SIS=1 AND Activo=1;
IF @tipo IS NULL OR @resguardo IS NULL THROW 51000,'Falta el contexto de la prueba.',1;
EXEC sys.sp_set_session_context @key=N'EmpresaId',@value=1;
EXEC ALMA.SP_MantenimientoBien @Action=1,@FKIdTipoBien_ALMA=@tipo,@FKIdArea_SIS=@area,
 @Descripcion=N'ROLLBACK-LOCALIZADO-SIN-RESGUARDO',@ValorActual=100,@FechaAdq='20261203',@Localizado=1,@EsContabilizado=0,@IdUser=1,@Id=@id OUTPUT;
IF NOT EXISTS(SELECT 1 FROM ALMA.Bien WHERE PKIdBien=@id AND Localizado=1 AND EstaResguardado=0 AND Resguardo IS NULL)
 THROW 51000,'Localizado sin resguardo produjo un estado incorrecto.',1;
PRINT 'PASS: localizado sin resguardo permanece disponible';
SET @id=NULL;
EXEC ALMA.SP_MantenimientoBien @Action=1,@FKIdTipoBien_ALMA=@tipo,@FKIdArea_SIS=@area,
 @Descripcion=N'ROLLBACK-CON-RESGUARDO',@ValorActual=100,@FechaAdq='20261203',@Localizado=1,@Resguardo=@resguardo,@EsContabilizado=0,@IdUser=1,@Id=@id OUTPUT;
IF NOT EXISTS(SELECT 1 FROM ALMA.Bien WHERE PKIdBien=@id AND EstaResguardado=1 AND Resguardo=@resguardo)
 OR NOT EXISTS(SELECT 1 FROM ALMA.ResguardoDetalle WHERE FKIdBien_ALMA=@id AND FKIdResguardo_ALMA=@resguardo AND Activo=1)
 THROW 51000,'El resguardo inicial no quedó relacionado.',1;
PRINT 'PASS: resguardo inicial genera estado y detalle consistentes';
ROLLBACK;
PRINT 'ROLLBACK: ninguna alta de esta prueba queda guardada';
