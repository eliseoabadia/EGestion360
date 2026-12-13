using EG.Infraestructure.Models;
using Microsoft.EntityFrameworkCore;

namespace EG.Infrastructure;

/// <summary>Composable ownership restriction; executed with the consuming SQL query.</summary>
public static class PolizaOwnershipQuery
{
    public static IQueryable<int> ForeignPolicyIds(EGestionContext db, int? company) =>
        company is not > 0
            ? db.Polizas.Select(policy => policy.PkidPoliza)
            : db.Database.SqlQuery<int>($"SELECT FKIdPoliza_CONTA AS Value FROM CONTA.PolizaRequisicion WHERE FKIdEmpresa_SIS<>{company.Value}");
}
