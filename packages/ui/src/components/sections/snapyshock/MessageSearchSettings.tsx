import React from 'react';

import { Button } from '@/components/ui/button';
import {
  SETTINGS_HELPER_CLASS,
  SettingsCheckboxRow,
  SettingsFieldRow,
  SettingsInset,
  SettingsSection,
} from '@/components/sections/shared/SettingsSection';
import { useI18n } from '@/lib/i18n';
import { getCurrentIntlLocale } from '@/lib/i18n/intl';
import {
  deleteMessageSearchIndex,
  readMessageSearchStatus,
  type MessageSearchServerStatus,
} from '@/lib/messageSearch';
import { useUIStore } from '@/stores/useUIStore';

const STATUS_POLL_MS = 2_000;

type StatusView =
  | { kind: 'loading' }
  | { kind: 'error' }
  | { kind: 'ready'; status: MessageSearchServerStatus };

const isSettled = (status: MessageSearchServerStatus, enabled: boolean): boolean => {
  if (status.state === 'unsupported' || status.state === 'failed') return true;
  if (!enabled) return status.state === 'off';
  return status.state === 'on' && status.index?.backfill.state !== 'running';
};

const formatSize = (bytes: number): string => {
  const megabytes = bytes / 1_000_000;
  return new Intl.NumberFormat(getCurrentIntlLocale(), {
    style: 'unit',
    unit: 'megabyte',
    maximumFractionDigits: megabytes < 10 ? 1 : 0,
  }).format(megabytes);
};

export const MessageSearchSettings: React.FC = () => {
  const { t } = useI18n();
  const enabled = useUIStore((state) => state.messageSearchEnabled);
  const setEnabled = useUIStore((state) => state.setMessageSearchEnabled);
  const [view, setView] = React.useState<StatusView>({ kind: 'loading' });
  const [working, setWorking] = React.useState(false);

  React.useEffect(() => {
    const controller = new AbortController();
    let timer: ReturnType<typeof setTimeout> | undefined;
    const poll = () => {
      readMessageSearchStatus(controller.signal)
        .then((status) => {
          if (controller.signal.aborted) return;
          setView({ kind: 'ready', status });
          if (!isSettled(status, enabled)) timer = setTimeout(poll, STATUS_POLL_MS);
        })
        .catch(() => {
          if (!controller.signal.aborted) setView({ kind: 'error' });
        });
    };
    poll();
    return () => {
      controller.abort();
      clearTimeout(timer);
    };
  }, [enabled]);

  const handleDelete = React.useCallback(() => {
    setWorking(true);
    deleteMessageSearchIndex()
      .then((status) => setView({ kind: 'ready', status }))
      .catch(() => setView({ kind: 'error' }))
      .finally(() => setWorking(false));
  }, []);

  const status = view.kind === 'ready' ? view.status : null;
  const unsupported = status?.state === 'unsupported';
  const size = formatSize(status?.sizeBytes ?? 0);

  let statusText: string;
  if (view.kind === 'loading') statusText = t('settings.snapyshock.messageSearch.status.loading');
  else if (view.kind === 'error') statusText = t('settings.snapyshock.messageSearch.status.error');
  else if (view.status.state === 'unsupported') statusText = t('settings.snapyshock.messageSearch.status.unsupported');
  else if (!enabled) {
    statusText = view.status.sizeBytes > 0
      ? t('settings.snapyshock.messageSearch.status.offWithFile', { size })
      : t('settings.snapyshock.messageSearch.status.off');
  } else if (view.status.state === 'failed') statusText = t('settings.snapyshock.messageSearch.status.failed');
  else if (view.status.state === 'on' && view.status.index?.backfill.state === 'running') {
    statusText = t('settings.snapyshock.messageSearch.status.indexing', {
      done: view.status.index.backfill.done,
      total: view.status.index.backfill.total,
      size,
    });
  } else if (view.status.state === 'on' && view.status.index) {
    statusText = t('settings.snapyshock.messageSearch.status.ready', {
      sessions: view.status.index.sessions,
      messages: view.status.index.messages,
      size,
    });
  } else {
    statusText = t('settings.snapyshock.messageSearch.status.loading');
  }

  return (
    <SettingsSection title={t('settings.snapyshock.messageSearch.title')} settingsItem="chat.message-search">
      <SettingsCheckboxRow
        settingsItem="chat.message-search-enabled"
        checked={enabled}
        onChange={setEnabled}
        disabled={unsupported}
        label={t('settings.snapyshock.messageSearch.field.enabled')}
        ariaLabel={t('settings.snapyshock.messageSearch.field.enabled')}
        info={t('settings.snapyshock.messageSearch.field.enabledInfo')}
      />
      <SettingsInset>
        <SettingsFieldRow label={t('settings.snapyshock.messageSearch.field.index')}>
          {enabled ? (
            <Button
              type="button"
              variant="outline"
              size="xs"
              className="!font-normal"
              onClick={handleDelete}
              disabled={working || (status?.state !== 'on' && status?.state !== 'failed')}
            >
              {working ? t('settings.snapyshock.messageSearch.actions.working') : t('settings.snapyshock.messageSearch.actions.rebuild')}
            </Button>
          ) : (
            <Button
              type="button"
              variant="outline"
              size="xs"
              className="!font-normal"
              onClick={handleDelete}
              disabled={working || !status || status.state === 'on' || status.sizeBytes === 0}
            >
              {working ? t('settings.snapyshock.messageSearch.actions.working') : t('settings.snapyshock.messageSearch.actions.delete')}
            </Button>
          )}
        </SettingsFieldRow>
        <p className={SETTINGS_HELPER_CLASS} aria-live="polite">{statusText}</p>
      </SettingsInset>
    </SettingsSection>
  );
};
