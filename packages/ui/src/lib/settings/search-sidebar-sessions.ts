import type { SettingsSearchItem } from './search';

export const SIDEBAR_SESSION_SEARCH_ITEMS: readonly SettingsSearchItem[] = [
  {
    id: 'sessions.show-chats',
    page: 'sessions',
    titleKey: 'settings.snapyshock.defaults.field.showChats',
    keywords: ['chats', 'sidebar', 'hide', 'show', 'section'],
    isAvailable: (ctx) => !ctx.isVSCode,
  },
  {
    id: 'sessions.show-subagents',
    page: 'sessions',
    titleKey: 'settings.snapyshock.defaults.field.showSubagents',
    descriptionKey: 'settings.snapyshock.defaults.field.showSubagentsInfo',
    keywords: ['subagent', 'sub-agent', 'sidebar', 'hide', 'show', 'children', 'tree'],
  },
  {
    id: 'sessions.work-auto-done',
    page: 'sessions',
    titleKey: 'settings.snapyshock.sessionWork.field.autoDone',
    descriptionKey: 'settings.snapyshock.sessionWork.field.autoDoneInfo',
    keywords: ['in work', 'auto', 'done', 'settle', 'inactive', 'days', 'clear'],
  },
];
