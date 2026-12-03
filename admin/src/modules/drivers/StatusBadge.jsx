const LABELS = {
  PENDING: 'Pending',
  APPROVED: 'Approved',
  REJECTED: 'Rejected',
  ACTIVE: 'Active',
  SUSPENDED: 'Suspended',
  DEACTIVATED: 'Deactivated',
};

export function StatusBadge({ status }) {
  return <span className={`dr-badge dr-badge-${String(status).toLowerCase()}`}>{LABELS[status] ?? status}</span>;
}
