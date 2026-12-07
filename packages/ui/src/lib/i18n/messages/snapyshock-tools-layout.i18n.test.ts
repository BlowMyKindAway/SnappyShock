import { describe, expect, test } from 'bun:test';

import { LOCALES } from '../runtime';
import { snapyshockToolsLayoutI18n } from './snapyshock-tools-layout.i18n';

describe('SnapyShock Tools layout translations', () => {
  test('every locale has every key, filled in', () => {
    const englishKeys = Object.keys(snapyshockToolsLayoutI18n.en).sort();
    for (const locale of LOCALES) {
      const dictionary: Record<string, string> = snapyshockToolsLayoutI18n[locale];
      expect(Object.keys(dictionary).sort()).toEqual(englishKeys);
      for (const key of englishKeys) {
        expect(dictionary[key]?.trim()).toBeTruthy();
      }
    }
  });

  test('group headings are translated, not copied from English', () => {
    for (const locale of LOCALES) {
      if (locale === 'en') continue;
      for (const key of ['settings.snapyshock.tools.group.work', 'settings.snapyshock.tools.group.chat', 'settings.snapyshock.tools.group.knowledge'] as const) {
        expect(`${locale} ${snapyshockToolsLayoutI18n[locale][key]}`).not.toBe(`${locale} ${snapyshockToolsLayoutI18n.en[key]}`);
      }
    }
  });
});
