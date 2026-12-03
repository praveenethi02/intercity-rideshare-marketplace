import { useState } from 'react';
import { errorMessage } from '../../lib/api';
import { driversApi, REASON_MAX_LENGTH } from './driversApi';
import { StatusBadge } from './StatusBadge';

const ACTIVE = 'ACTIVE';
const SUSPENDED = 'SUSPENDED';
const DEACTIVATED = 'DEACTIVATED';

// The changes an admin can make from each status.
const NEXT = {
  [ACTIVE]: [SUSPENDED, DEACTIVATED],
  [SUSPENDED]: [ACTIVE, DEACTIVATED],
  [DEACTIVATED]: [ACTIVE],
};

const ACTION = {
  [ACTIVE]: { label: 'Activate', confirm: 'Confirm activation', done: 'Driver account activated.', style: 'button-primary' },
  [SUSPENDED]: { label: 'Suspend', confirm: 'Confirm suspension', done: 'Driver account suspended.', style: 'button-danger' },
  [DEACTIVATED]: { label: 'Deactivate', confirm: 'Confirm deactivation', done: 'Driver account deactivated.', style: 'button-danger' },
};

/**
 * SCRUM-47: shows a driver's account status and lets the admin suspend, deactivate or activate it.
 * Only an approved and active driver can publish trips.
 */
export default function AccountStatusCard({ driver, name, onChanged }) {
  const [choice, setChoice] = useState(null); // The status waiting to be confirmed.
  const [reason, setReason] = useState('');
  const [saving, setSaving] = useState(false);

  if (!driver) {
    return (
      <section className="dr-card dr-account">
        <h2>Account</h2>
        <p className="muted">The account status could not be loaded. Reload the page to try again.</p>
      </section>
    );
  }

  const cancel = () => {
    setChoice(null);
    setReason('');
  };

  const submit = async (event) => {
    event.preventDefault();
    setSaving(true);
    try {
      const body = choice === ACTIVE ? { status: ACTIVE } : { status: choice, reason: reason.trim() };
      await driversApi.setAccountStatus(driver.id, body);
      onChanged({ ok: true, text: ACTION[choice].done });
      cancel();
    } catch (err) {
      onChanged({ ok: false, text: errorMessage(err) });
    } finally {
      setSaving(false);
    }
  };

  const needsReason = choice && choice !== ACTIVE;

  return (
    <section className="dr-card dr-account">
      <h2>Account</h2>
      <dl>
        <dt>Account status</dt>
        <dd>
          <StatusBadge status={driver.accountStatus} />
        </dd>
      </dl>

      {!choice && (
        <div className="dr-actions dr-account-actions">
          {(NEXT[driver.accountStatus] ?? []).map((status) => (
            <button key={status} type="button" className={`button ${ACTION[status].style}`} onClick={() => setChoice(status)}>
              {ACTION[status].label}
            </button>
          ))}
        </div>
      )}

      {choice && (
        <form className="dr-account-actions" onSubmit={submit}>
          {needsReason ? (
            <label className="dr-reason">
              Why are you {choice === SUSPENDED ? 'suspending' : 'deactivating'} {name}? This is saved in the audit log.
              <textarea
                rows={3}
                required
                maxLength={REASON_MAX_LENGTH}
                value={reason}
                onChange={(event) => setReason(event.target.value)}
              />
            </label>
          ) : (
            <p>Activate {name}? If they are approved, they will be able to publish trips again.</p>
          )}
          <div className="dr-actions">
            <button
              type="submit"
              className={`button ${ACTION[choice].style}`}
              disabled={saving || (needsReason && !reason.trim())}
            >
              {ACTION[choice].confirm}
            </button>
            <button type="button" className="button" disabled={saving} onClick={cancel}>
              Cancel
            </button>
          </div>
        </form>
      )}
    </section>
  );
}
