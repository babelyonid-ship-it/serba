import { DIFF_GAP, getChangedDiffLines } from 'ee/work_items/utils/description_diff';

const unchanged = (text) => `<span class="idiff">${text}</span>`;
const added = (text) => `<span class="idiff addition">${text}</span>`;
const deleted = (text) => `<span class="idiff deletion">${text}</span>`;

describe('getChangedDiffLines', () => {
  it.each`
    scenario                                  | diff                                                                                                              | expected
    ${'a change inside a line'}               | ${unchanged('Intro.\n\nLive on the ') + deleted('Overview') + added('Pipelines') + unchanged(' page.\n\nOutro.')} | ${`${DIFF_GAP}\n${unchanged('Live on the ') + deleted('Overview') + added('Pipelines') + unchanged(' page.')}\n${DIFF_GAP}`}
    ${'an added line'}                        | ${unchanged('Intro.') + added('↵\nNew line.') + unchanged('\nOutro.')}                                            | ${`${unchanged('Intro.') + added('↵')}\n${added('New line.')}\n${DIFF_GAP}`}
    ${'a deleted line'}                       | ${unchanged('Intro.\n') + deleted('Old line.↵\n') + unchanged('Outro.')}                                          | ${`${DIFF_GAP}\n${deleted('Old line.↵')}\n${DIFF_GAP}`}
    ${'changes with unchanged lines between'} | ${added('First') + unchanged(' line.\nKept.\nKept too.\nLast ') + deleted('line')}                                | ${`${added('First') + unchanged(' line.')}\n${DIFF_GAP}\n${unchanged('Last ') + deleted('line')}`}
    ${'changes on neighboring lines'}         | ${added('One') + unchanged('\n') + added('Two')}                                                                  | ${`${added('One')}\n${added('Two')}`}
    ${'blank lines around a change'}          | ${unchanged('\n') + added('Only') + unchanged('\n')}                                                              | ${added('Only')}
  `('keeps only the changed lines for $scenario', ({ diff, expected }) => {
    expect(getChangedDiffLines(diff)).toBe(expected);
  });

  it('escapes the text of each segment', () => {
    expect(getChangedDiffLines(added('&lt;b&gt;bold&lt;/b&gt;'))).toBe(
      added('&lt;b&gt;bold&lt;/b&gt;'),
    );
  });

  it('returns a diff without changed lines as it is', () => {
    const diff = unchanged('Intro.\nOutro.');

    expect(getChangedDiffLines(diff)).toBe(diff);
  });
});
