export const LINEAR_URL_CASES: ReadonlyArray<readonly [url: string, identifier: string | null]> = [
  ['https://linear.app/snapyshock/issue/ENG-12', 'ENG-12'],
  ['https://linear.app/snapyshock/issue/eng-12/broken-login', 'ENG-12'],
  ['https://www.linear.app/snapyshock/issue/OPE-282?foo=1#c', 'OPE-282'],
  ['http://LINEAR.app/snapyshock/issue/a1-7/', 'A1-7'],
  ['https://linear.app/issue/ENG-12', null],
  ['https://linear.app/snapyshock/project/ENG-12', null],
  ['https://linear.app/snapyshock/issue/12', null],
  ['https://linear.app.evil.test/snapyshock/issue/ENG-12', null],
  ['https://example.com/snapyshock/issue/ENG-12', null],
  ['linear://snapyshock/issue/ENG-12', null],
  ['ENG-12', null],
  ['', null],
];
