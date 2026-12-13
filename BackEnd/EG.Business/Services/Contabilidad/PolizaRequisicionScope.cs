using EG.Infraestructure.Models;
using Microsoft.EntityFrameworkCore;

namespace EG.Business.Services.Contabilidad;

/// <summary>Scope for general policies, whose owner is persisted on the requisition mapping.</summary>
internal static class PolizaRequisicionScope
{
    public static IQueryable<int> ForeignPolicyIdsQuery(EGestionContext db, int? company) =>
        EG.Infrastructure.PolizaOwnershipQuery.ForeignPolicyIds(db, company);

    public static Task<int[]> ForeignPolicyIdsAsync(EGestionContext db, int? company) =>
        ForeignPolicyIdsQuery(db, company).ToArrayAsync();
}
