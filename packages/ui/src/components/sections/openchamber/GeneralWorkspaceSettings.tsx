import React from 'react';

import { NumberInput } from '@/components/ui/number-input';
import { Textarea } from '@/components/ui/textarea';
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select';
import {
  SettingsSection,
  SettingsFieldRow,
  SettingsStackedField,
  SettingsCheckboxRow,
  SettingsChipGroup,
  SETTINGS_NUMBER_INPUT_CLASS,
  SETTINGS_NUMBER_STEPPER_ROW_CLASS,
  SETTINGS_NUMBER_UNIT_CLASS,
  SETTINGS_OPTION_STACK_CLASS,
  SETTINGS_SELECT_ROW_TRIGGER_CLASS,
} from '@/components/sections/shared/SettingsSection';
import { LIVE_BROWSER_TABS_MAX, LIVE_BROWSER_TABS_MIN } from '@/lib/browser/liveTabs';
import { useRuntimeAPIs } from '@/hooks/useRuntimeAPIs';
import type { TerminalShellOption } from '@/lib/api/types';
import { parseVimMappings } from '@/lib/codemirror/vimMappings';
import { isDesktopShell, isVSCodeRuntime } from '@/lib/desktop';
import { useDeviceInfo } from '@/lib/device';
import { setDirectoryShowHidden, useDirectoryShowHidden } from '@/lib/directoryShowHidden';
import { useI18n, type I18nKey } from '@/lib/i18n';
import { updateDesktopSettings } from '@/lib/persistence';
import { subscribeRuntimeEndpointChanged } from '@/lib/runtime-switch';
import { formatShortcutForDisplay } from '@/lib/shortcuts';
import { isTerminalShell } from '@/lib/terminalShell';
import { useConfigStore } from '@/stores/useConfigStore';
import { useEnterpriseMode, useEnterprisePolicyStore } from '@/stores/useEnterprisePolicyStore';
import { useUIStore } from '@/stores/useUIStore';
import { MobileWorkspaceTabsSettings } from './MobileWorkspaceTabsSettings';

const MESSAGE_STREAM_TRANSPORT_OPTIONS: Array<{ id: 'auto' | 'ws' | 'sse'; labelKey: I18nKey; descriptionKey: I18nKey }> = [
  {
    id: 'auto',
    labelKey: 'settings.snapyshock.visual.option.messageTransport.auto.label',
    descriptionKey: 'settings.snapyshock.visual.option.messageTransport.auto.description',
  },
  {
    id: 'ws',
    labelKey: 'settings.snapyshock.visual.option.messageTransport.ws.label',
    descriptionKey: 'settings.snapyshock.visual.option.messageTransport.ws.description',
  },
  {
    id: 'sse',
    labelKey: 'settings.snapyshock.visual.option.messageTransport.sse.label',
    descriptionKey: 'settings.snapyshock.visual.option.messageTransport.sse.description',
  },
];

const FilesAndEditorSection: React.FC = () => {
  const { t } = useI18n();
  const { isMobile } = useDeviceInfo();
  const isVSCode = isVSCodeRuntime();
  const fileEditorKeymap = useUIStore((state) => state.fileEditorKeymap);
  const setFileEditorKeymap = useUIStore((state) => state.setFileEditorKeymap);
  const fileEditorVimMappings = useUIStore((state) => state.fileEditorVimMappings);
  const setFileEditorVimMappings = useUIStore((state) => state.setFileEditorVimMappings);
  const fileTreeSide = useUIStore((state) => state.fileTreeSide);
  const setFileTreeSide = useUIStore((state) => state.setFileTreeSide);
  const autoSaveEnabled = useUIStore((state) => state.autoSaveEnabled);
  const setAutoSaveEnabled = useUIStore((state) => state.setAutoSaveEnabled);
  const confirmFileTreeMove = useUIStore((state) => state.confirmFileTreeMove);
  const setConfirmFileTreeMove = useUIStore((state) => state.setConfirmFileTreeMove);
  const directoryShowHidden = useDirectoryShowHidden();
  const fileViewerPreview = useConfigStore((state) => state.settingsDefaultFileViewerPreview);
  const setFileViewerPreview = useConfigStore((state) => state.setSettingsDefaultFileViewerPreview);
  const invalidVimMappingLines = React.useMemo(
    () => parseVimMappings(fileEditorVimMappings).invalidLines,
    [fileEditorVimMappings],
  );

  const handleFileViewerPreviewChange = React.useCallback((enabled: boolean) => {
    setFileViewerPreview(enabled);
    void updateDesktopSettings({ defaultFileViewerPreview: enabled });
    window.dispatchEvent(new CustomEvent('snapyshock:file-viewer-preview-mode-changed', { detail: { enabled } }));
  }, [setFileViewerPreview]);

  const showTreeControls = !isVSCode && !isMobile;

  return (
    <SettingsSection title={t('settings.layout.general.files.title')} contentClassName="space-y-4">
      <div>
        <SettingsFieldRow
          label={t('settings.snapyshock.visual.field.fileEditorKeymap')}
          settingsItem="appearance.file-editor-keymap"
        >
          <SettingsChipGroup
            value={fileEditorKeymap}
            onChange={setFileEditorKeymap}
            aria-label={t('settings.snapyshock.visual.field.fileEditorKeymap')}
            options={[
              { value: 'default', label: t('settings.snapyshock.visual.option.fileEditorKeymap.default') },
              { value: 'vim', label: t('settings.snapyshock.visual.option.fileEditorKeymap.vim') },
            ]}
          />
        </SettingsFieldRow>
        {fileEditorKeymap === 'vim' ? (
          <SettingsStackedField
            label={t('settings.snapyshock.visual.field.fileEditorVimMappings')}
            info={t('settings.snapyshock.visual.field.fileEditorVimMappingsInfo')}
            description={invalidVimMappingLines.length > 0
              ? t('settings.snapyshock.visual.field.fileEditorVimMappingsInvalid', { lines: invalidVimMappingLines.join(', ') })
              : undefined}
            descriptionPlacement="after"
            settingsItem="appearance.file-editor-vim-mappings"
            className="pt-1 pb-2"
          >
            <Textarea
              dir="ltr"
              value={fileEditorVimMappings}
              onChange={(event) => setFileEditorVimMappings(event.target.value)}
              placeholder="inoremap jk <Esc>"
              aria-label={t('settings.snapyshock.visual.field.fileEditorVimMappings')}
              rows={4}
              spellCheck={false}
              className="w-full font-mono typography-meta"
            />
          </SettingsStackedField>
        ) : null}
        {showTreeControls ? (
          <SettingsFieldRow
            label={t('settings.snapyshock.visual.field.fileTreeSide')}
            settingsItem="appearance.file-tree-side"
          >
            <SettingsChipGroup
              value={fileTreeSide}
              onChange={setFileTreeSide}
              aria-label={t('settings.snapyshock.visual.field.fileTreeSide')}
              options={[
                { value: 'left', label: t('settings.snapyshock.visual.option.fileTreeSide.left') },
                { value: 'right', label: t('settings.snapyshock.visual.option.fileTreeSide.right') },
              ]}
            />
          </SettingsFieldRow>
        ) : null}
      </div>

      <div className={SETTINGS_OPTION_STACK_CLASS}>
        <SettingsCheckboxRow
          checked={autoSaveEnabled}
          onChange={setAutoSaveEnabled}
          label={t('settings.snapyshock.visual.field.autoSaveEnabled')}
          ariaLabel={t('settings.snapyshock.visual.field.autoSaveEnabledAria')}
          info={t('settings.snapyshock.visual.field.autoSaveEnabledInfo')}
          settingsItem="appearance.auto-save-enabled"
        />
        {showTreeControls ? (
          <SettingsCheckboxRow
            checked={confirmFileTreeMove}
            onChange={setConfirmFileTreeMove}
            label={t('settings.snapyshock.visual.field.confirmFileTreeMove')}
            ariaLabel={t('settings.snapyshock.visual.field.confirmFileTreeMove')}
            settingsItem="appearance.confirm-file-tree-move"
          />
        ) : null}
        {!isVSCode ? (
          <SettingsCheckboxRow
            checked={directoryShowHidden}
            onChange={setDirectoryShowHidden}
            label={t('settings.snapyshock.visual.field.showDotfiles')}
            ariaLabel={t('settings.snapyshock.visual.field.showDotfilesAria')}
            settingsItem="chat.dotfiles"
          />
        ) : null}
        <SettingsCheckboxRow
          checked={fileViewerPreview}
          onChange={handleFileViewerPreviewChange}
          label={t('settings.snapyshock.defaults.field.openFilesPreview')}
          ariaLabel={t('settings.snapyshock.defaults.field.openFilesPreviewAria')}
          settingsItem="general.file-viewer-preview"
        />
      </div>
    </SettingsSection>
  );
};

const TerminalSection: React.FC = () => {
  const { t } = useI18n();
  const { isMobile } = useDeviceInfo();
  const { terminal } = useRuntimeAPIs();
  const terminalShell = useUIStore((state) => state.terminalShell);
  const setTerminalShell = useUIStore((state) => state.setTerminalShell);
  const terminalLoginShells = useUIStore((state) => state.terminalLoginShells);
  const setTerminalLoginShells = useUIStore((state) => state.setTerminalLoginShells);
  const showTerminalQuickKeysOnDesktop = useUIStore((state) => state.showTerminalQuickKeysOnDesktop);
  const setShowTerminalQuickKeysOnDesktop = useUIStore((state) => state.setShowTerminalQuickKeysOnDesktop);
  const terminalCloseOnExit = useUIStore((state) => state.terminalCloseOnExit);
  const setTerminalCloseOnExit = useUIStore((state) => state.setTerminalCloseOnExit);
  const terminalOpenOnProjectAction = useUIStore((state) => state.terminalOpenOnProjectAction);
  const setTerminalOpenOnProjectAction = useUIStore((state) => state.setTerminalOpenOnProjectAction);
  const [availableTerminalShells, setAvailableTerminalShells] = React.useState<TerminalShellOption[]>([]);
  const [terminalShellRuntimeEpoch, setTerminalShellRuntimeEpoch] = React.useState(0);

  React.useEffect(() => subscribeRuntimeEndpointChanged(() => {
    setAvailableTerminalShells([]);
    setTerminalShellRuntimeEpoch((epoch) => epoch + 1);
  }), []);

  React.useEffect(() => {
    let cancelled = false;
    if (!terminal.listShells) return;
    void terminal.listShells()
      .then((shells) => {
        if (!cancelled) setAvailableTerminalShells(shells);
      })
      .catch(() => {
        if (!cancelled) setAvailableTerminalShells([]);
      });
    return () => {
      cancelled = true;
    };
  }, [terminal, terminalShellRuntimeEpoch]);

  const terminalShellOptions = React.useMemo(() => {
    const explicitShells = availableTerminalShells.filter((shell) => shell.id !== 'auto');
    if (terminalShell === 'auto' || explicitShells.some((shell) => shell.id === terminalShell)) {
      return explicitShells;
    }
    return [{ id: terminalShell, name: terminalShell, supportsLogin: false }, ...explicitShells];
  }, [availableTerminalShells, terminalShell]);
  const terminalShellSupportsLogin = availableTerminalShells.find((shell) => shell.id === terminalShell)?.supportsLogin === true;
  const terminalLoginShellEnabled = terminalLoginShells.includes(terminalShell);
  const setTerminalLoginShellEnabled = (enabled: boolean) => {
    setTerminalLoginShells(enabled
      ? [...terminalLoginShells.filter((shell) => shell !== terminalShell), terminalShell]
      : terminalLoginShells.filter((shell) => shell !== terminalShell));
  };

  return (
    <SettingsSection title={t('settings.layout.general.terminal.title')} contentClassName="space-y-3">
      <SettingsFieldRow
        label={t('settings.snapyshock.visual.field.terminalShell')}
        info={t('settings.snapyshock.visual.field.terminalShellHint')}
        settingsItem="appearance.terminal-shell"
      >
        <Select value={terminalShell} onValueChange={(value) => { if (isTerminalShell(value)) setTerminalShell(value); }}>
          <SelectTrigger aria-label={t('settings.snapyshock.visual.field.terminalShellAria')} className={SETTINGS_SELECT_ROW_TRIGGER_CLASS}>
            <SelectValue>
              {terminalShell === 'auto'
                ? t('settings.snapyshock.visual.option.terminalShell.auto')
                : terminalShellOptions.find((shell) => shell.id === terminalShell)?.name ?? terminalShell}
            </SelectValue>
          </SelectTrigger>
          <SelectContent>
            <SelectItem value="auto">{t('settings.snapyshock.visual.option.terminalShell.auto')}</SelectItem>
            {terminalShellOptions.map((shell) => (
              <SelectItem key={shell.id} value={shell.id}>{shell.name}</SelectItem>
            ))}
          </SelectContent>
        </Select>
      </SettingsFieldRow>
      <div className={SETTINGS_OPTION_STACK_CLASS}>
        {terminalShellSupportsLogin ? (
          <SettingsCheckboxRow
            checked={terminalLoginShellEnabled}
            onChange={setTerminalLoginShellEnabled}
            label={t('settings.snapyshock.visual.field.terminalLoginShell')}
            ariaLabel={t('settings.snapyshock.visual.field.terminalLoginShell')}
            settingsItem="appearance.terminal-login-shell"
          />
        ) : null}
        <SettingsCheckboxRow
          checked={terminalCloseOnExit}
          onChange={setTerminalCloseOnExit}
          label={t('settings.snapyshock.visual.field.terminalCloseOnExit')}
          ariaLabel={t('settings.snapyshock.visual.field.terminalCloseOnExit')}
          info={t('settings.snapyshock.visual.field.terminalCloseOnExitInfo')}
          settingsItem="appearance.terminal-close-on-exit"
        />
        {!isMobile ? (
          <SettingsCheckboxRow
            checked={terminalOpenOnProjectAction}
            onChange={setTerminalOpenOnProjectAction}
            label={t('settings.snapyshock.visual.field.terminalOpenOnProjectAction')}
            ariaLabel={t('settings.snapyshock.visual.field.terminalOpenOnProjectAction')}
            info={t('settings.snapyshock.visual.field.terminalOpenOnProjectActionInfo')}
            settingsItem="appearance.terminal-open-on-project-action"
          />
        ) : null}
        {!isMobile ? (
          <SettingsCheckboxRow
            checked={showTerminalQuickKeysOnDesktop}
            onChange={setShowTerminalQuickKeysOnDesktop}
            label={t('settings.snapyshock.visual.field.terminalQuickKeys')}
            ariaLabel={t('settings.snapyshock.visual.field.terminalQuickKeysAria')}
            settingsItem="appearance.terminal-quick-keys"
            info={t('settings.snapyshock.visual.field.terminalQuickKeysTooltip', {
              control: formatShortcutForDisplay('ctrl'),
              alt: formatShortcutForDisplay('alt'),
            })}
          />
        ) : null}
      </div>
    </SettingsSection>
  );
};

const PanelsAndLinksSection: React.FC = () => {
  const { t } = useI18n();
  const { isMobile } = useDeviceInfo();
  const sessionTabsEnabled = useUIStore((state) => state.sessionTabsEnabled);
  const setSessionTabsEnabled = useUIStore((state) => state.setSessionTabsEnabled);
  const sessionTabsPerWorkspace = useUIStore((state) => state.sessionTabsPerWorkspace);
  const setSessionTabsPerWorkspace = useUIStore((state) => state.setSessionTabsPerWorkspace);
  const layoutAnimations = useUIStore((state) => state.layoutAnimations);
  const setLayoutAnimations = useUIStore((state) => state.setLayoutAnimations);
  const openLinksInBrowserPanel = useUIStore((state) => state.openLinksInBrowserPanel);
  const setOpenLinksInBrowserPanel = useUIStore((state) => state.setOpenLinksInBrowserPanel);
  const liveBrowserTabLimit = useUIStore((state) => state.liveBrowserTabLimit);
  const setLiveBrowserTabLimit = useUIStore((state) => state.setLiveBrowserTabLimit);
  const openTrackerLinksOnBoard = useUIStore((state) => state.openTrackerLinksOnBoard);
  const setOpenTrackerLinksOnBoard = useUIStore((state) => state.setOpenTrackerLinksOnBoard);
  const alwaysShowScrollbars = useUIStore((state) => state.alwaysShowScrollbars === true);
  const setAlwaysShowScrollbars = useUIStore((state) => state.setAlwaysShowScrollbars);

  return (
    <SettingsSection title={t('settings.layout.general.panels.title')} contentClassName={SETTINGS_OPTION_STACK_CLASS}>
      {!isMobile ? (
        <SettingsCheckboxRow
          checked={sessionTabsEnabled}
          onChange={setSessionTabsEnabled}
          label={t('settings.snapyshock.visual.field.sessionTabs')}
          ariaLabel={t('settings.snapyshock.visual.field.sessionTabsAria')}
          info={t('settings.snapyshock.visual.field.sessionTabsInfo')}
          settingsItem="appearance.session-tabs"
        />
      ) : null}
      {!isMobile && sessionTabsEnabled ? (
        <SettingsCheckboxRow
          checked={sessionTabsPerWorkspace}
          onChange={setSessionTabsPerWorkspace}
          label={t('settings.snapyshock.visual.field.sessionTabsPerWorkspace')}
          ariaLabel={t('settings.snapyshock.visual.field.sessionTabsPerWorkspaceAria')}
          info={t('settings.snapyshock.visual.field.sessionTabsPerWorkspaceInfo')}
          className="ps-6"
        />
      ) : null}
      {!isMobile ? (
        <SettingsCheckboxRow
          checked={layoutAnimations}
          onChange={setLayoutAnimations}
          label={t('settings.snapyshock.visual.field.layoutAnimations')}
          ariaLabel={t('settings.snapyshock.visual.field.layoutAnimationsAria')}
          info={t('settings.snapyshock.visual.field.layoutAnimationsInfo')}
          settingsItem="appearance.layout-animations"
        />
      ) : null}
      {isDesktopShell() && !isMobile ? (
        <SettingsCheckboxRow
          checked={openLinksInBrowserPanel}
          onChange={setOpenLinksInBrowserPanel}
          label={t('settings.snapyshock.visual.field.openLinksInBrowserPanel')}
          ariaLabel={t('settings.snapyshock.visual.field.openLinksInBrowserPanel')}
          info={t('settings.snapyshock.visual.field.openLinksInBrowserPanelInfo')}
          settingsItem="appearance.open-links-in-browser-panel"
        />
      ) : null}
      <SettingsCheckboxRow
        checked={alwaysShowScrollbars}
        onChange={setAlwaysShowScrollbars}
        label={t('settings.snapyshock.visual.field.alwaysShowScrollbars')}
        info={t('settings.snapyshock.visual.field.alwaysShowScrollbarsHint')}
        settingsItem="appearance.scrollbars"
      />
      <SettingsCheckboxRow
        checked={openTrackerLinksOnBoard}
        onChange={setOpenTrackerLinksOnBoard}
        label={t('settings.snapyshock.visual.field.openTrackerLinksOnBoard')}
        ariaLabel={t('settings.snapyshock.visual.field.openTrackerLinksOnBoard')}
        info={t('settings.snapyshock.visual.field.openTrackerLinksOnBoardInfo')}
        settingsItem="appearance.open-tracker-links-on-board"
      />
      {isDesktopShell() && !isMobile ? (
        <SettingsFieldRow
          label={t('settings.snapyshock.visual.field.liveBrowserTabs')}
          info={t('settings.snapyshock.visual.field.liveBrowserTabsInfo')}
          settingsItem="appearance.live-browser-tabs"
        >
          <div className={SETTINGS_NUMBER_STEPPER_ROW_CLASS}>
            <NumberInput
              value={liveBrowserTabLimit}
              onValueChange={setLiveBrowserTabLimit}
              min={LIVE_BROWSER_TABS_MIN}
              max={LIVE_BROWSER_TABS_MAX}
              step={1}
              className={SETTINGS_NUMBER_INPUT_CLASS}
              deferExternalValueWhileFocused
              aria-label={t('settings.snapyshock.visual.field.liveBrowserTabs')}
            />
            <span className={SETTINGS_NUMBER_UNIT_CLASS}>
              {t('settings.snapyshock.visual.field.liveBrowserTabsUnit')}
            </span>
          </div>
        </SettingsFieldRow>
      ) : null}
    </SettingsSection>
  );
};

export const GeneralInterfaceSettings: React.FC = () => {
  const { isMobile } = useDeviceInfo();
  if (isVSCodeRuntime()) return null;
  return (
    <>
      <PanelsAndLinksSection />
      {isMobile ? <MobileWorkspaceTabsSettings /> : null}
    </>
  );
};

export const GeneralFilesAndTerminalSettings: React.FC = () => (
  <>
    <FilesAndEditorSection />
    {isVSCodeRuntime() ? null : <TerminalSection />}
  </>
);

export const GeneralConnectionAndPrivacySettings: React.FC = () => {
  const { t } = useI18n();
  const messageStreamTransport = useConfigStore((state) => state.settingsMessageStreamTransport);
  const setMessageStreamTransport = useConfigStore((state) => state.setSettingsMessageStreamTransport);
  const reportUsage = useUIStore((state) => state.reportUsage);
  const setReportUsage = useUIStore((state) => state.setReportUsage);
  const enterpriseMode = useEnterpriseMode();
  const doNotTrack = useEnterprisePolicyStore((state) => state.doNotTrack);
  const usageReportsBlockedKey: I18nKey | null = enterpriseMode
    ? 'settings.snapyshock.visual.field.sendAnonymousUsageReportsOffByEnterprise'
    : doNotTrack
      ? 'settings.snapyshock.visual.field.sendAnonymousUsageReportsOffByDoNotTrack'
      : null;
  const selectedTransport = MESSAGE_STREAM_TRANSPORT_OPTIONS.find((option) => option.id === messageStreamTransport);

  const handleMessageStreamTransportChange = React.useCallback((mode: 'auto' | 'ws' | 'sse') => {
    setMessageStreamTransport(mode);
    void updateDesktopSettings({ messageStreamTransport: mode });
  }, [setMessageStreamTransport]);

  const handleReportUsageChange = React.useCallback((enabled: boolean) => {
    setReportUsage(enabled);
    void updateDesktopSettings({ reportUsage: enabled });
  }, [setReportUsage]);

  return (
    <>
      <SettingsSection
        title={t('settings.snapyshock.visual.section.messageStreamTransport')}
        settingsItem="chat.message-transport"
        contentClassName="space-y-2"
      >
        <SettingsChipGroup
          value={messageStreamTransport}
          options={MESSAGE_STREAM_TRANSPORT_OPTIONS.map((option) => ({
            value: option.id,
            label: t(option.labelKey),
          }))}
          onChange={handleMessageStreamTransportChange}
          aria-label={t('settings.snapyshock.visual.section.messageStreamTransport')}
        />
        {selectedTransport ? (
          <p className="typography-meta text-muted-foreground">{t(selectedTransport.descriptionKey)}</p>
        ) : null}
      </SettingsSection>
      <SettingsSection title={t('settings.snapyshock.visual.section.privacy')}>
        <SettingsCheckboxRow
          checked={reportUsage && usageReportsBlockedKey === null}
          onChange={handleReportUsageChange}
          disabled={usageReportsBlockedKey !== null}
          description={usageReportsBlockedKey ? t(usageReportsBlockedKey) : undefined}
          label={t('settings.snapyshock.visual.field.sendAnonymousUsageReports')}
          info={t('settings.snapyshock.visual.field.sendAnonymousUsageReportsHint')}
          ariaLabel={t('settings.snapyshock.visual.field.sendAnonymousUsageReportsAria')}
          settingsItem="appearance.usage-reports"
        />
      </SettingsSection>
    </>
  );
};
