namespace EG.Business.Services.Contabilidad;

public sealed record PolizaHistoryDocument(string Stage, string Reference, DateTime Date, string Status, decimal? Amount, int? PolizaId);
public sealed record PolizaHistoryEntry(int Id, string Key, DateTime Date, string Concept, string Type, bool Authorized,
    IReadOnlyList<PolizaHistoryLine> Lines)
{
    public decimal Debit => Lines.Where(x => x.Active).Sum(x => x.Debit);
    public decimal Credit => Lines.Where(x => x.Active).Sum(x => x.Credit);
}
public sealed record PolizaHistoryLine(int Id, string Account, string AccountName, string Concept, decimal Debit, decimal Credit,
    int? Reference, string MovementType, bool Active,
    int? StageId = null, string? StageConcept = null, DateTime? AccountingDate = null,
    string? SourceDocument = null, string? PreviousKey = null, bool IsReversal = false, int? OriginalDetailId = null,
    bool? StageAuthorized = null);
public sealed record PolizaHistoryDocumentLine(string Document, int LineId, IReadOnlyList<PolizaHistoryField> Fields);
public sealed record PolizaHistoryField(string Label, string Value);
public sealed record PolizaHistory(int SelectedId, string SelectedKey, IReadOnlyList<int> RequisitionIds,
    IReadOnlyList<PolizaHistoryDocument> Documents, IReadOnlyList<PolizaHistoryEntry> Entries,
    IReadOnlyList<PolizaHistoryDocumentLine> DocumentLines);

