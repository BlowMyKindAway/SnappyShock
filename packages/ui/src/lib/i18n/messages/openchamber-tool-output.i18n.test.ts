import { describe, expect, test } from 'bun:test';

import { SNAPYSHOCK_ACTION_VERB_KEYS } from '@/components/chat/message/parts/openChamberToolEnvelope';
import { snapyshockToolOutputI18n } from './snapyshock-tool-output.i18n';

const locales = ['en', 'de', 'fr', 'nl', 'es', 'ja', 'pt-BR', 'uk', 'ko', 'pl', 'zh-CN', 'zh-TW', 'tr', 'ar', 'he'] as const;

describe('SnapyShock tool output translations', () => {
  test('every locale has every key, filled', () => {
    const keys = Object.keys(snapyshockToolOutputI18n.en).sort();
    for (const locale of locales) {
      const dictionary: Record<string, string> = snapyshockToolOutputI18n[locale];
      expect(Object.keys(dictionary).sort()).toEqual(keys);
      for (const key of keys) expect(dictionary[key]?.trim()).toBeTruthy();
    }
  });

  test('every action verb has a key', () => {
    for (const key of Object.values(SNAPYSHOCK_ACTION_VERB_KEYS)) {
      expect(key in snapyshockToolOutputI18n.en).toBe(true);
    }
  });
});
