import {
  environmentLabel,
  extractGroupOrProject,
  toSentenceCase,
  relativeNamespace,
  wrapQueryInGlqlBlock,
  copyQuerySource,
} from '~/glql/utils/common';
import { useMockLocationHelper } from 'helpers/mock_window_location_helper';
import { copyToClipboard } from '~/lib/utils/copy_to_clipboard';

jest.mock('~/lib/utils/copy_to_clipboard');

describe('extractGroupOrProject', () => {
  useMockLocationHelper();

  it.each`
    url                                                            | group                       | project
    ${'https://gitlab.com/gitlab-org/gitlab-test/-/issues'}        | ${undefined}                | ${'gitlab-org/gitlab-test'}
    ${'https://gitlab.com/groups/gitlab-org/-/issues'}             | ${'gitlab-org'}             | ${undefined}
    ${'https://gitlab.com/groups/gitlab-org/gitlab-test/-/issues'} | ${'gitlab-org/gitlab-test'} | ${undefined}
    ${'https://gitlab.com/gitlab-org/gitlab-test?view=1&scope=x'}  | ${undefined}                | ${'gitlab-org/gitlab-test'}
    ${'https://gitlab.com/groups/gitlab-org#panel-2'}              | ${'gitlab-org'}             | ${undefined}
    ${'https://gitlab.com/groupsio/app/-/issues'}                  | ${undefined}                | ${'groupsio/app'}
  `('returns the correct group or project', ({ url, group, project }) => {
    window.location.origin = 'https://gitlab.com';

    window.location.href = url;
    expect(extractGroupOrProject()).toEqual({ group, project });
  });

  it('removes gon.relative_url_root from the URL before parsing', () => {
    window.location.origin = 'https://gitlab.com';
    window.location.href = 'https://gitlab.com/gitlab/groups/gitlab-org/-/issues';

    gon.relative_url_root = '/gitlab';

    expect(extractGroupOrProject()).toEqual({
      group: 'gitlab-org',
      project: undefined,
    });
  });
});

describe('environmentLabel', () => {
  beforeEach(() => {
    gon.relative_url_root = '';
  });

  it('adds the project full path from the environment path', () => {
    expect(
      environmentLabel({ name: 'production', path: '/gitlab-org/gitlab/-/environments/1' }),
    ).toBe('production (gitlab-org/gitlab)');
  });

  it('keeps the project for a top-level namespace that starts with groups', () => {
    expect(environmentLabel({ name: 'production', path: '/groupsio/app/-/environments/3' })).toBe(
      'production (groupsio/app)',
    );
  });

  it('removes gon.relative_url_root from the environment path', () => {
    gon.relative_url_root = '/gitlab';

    expect(
      environmentLabel({ name: 'production', path: '/gitlab/gitlab-org/gitlab/-/environments/1' }),
    ).toBe('production (gitlab-org/gitlab)');
  });

  describe.each([undefined, null, ''])('with a path of %p', (path) => {
    it('falls back to the name', () => {
      expect(environmentLabel({ name: 'production', path })).toBe('production');
    });
  });
});

describe('toSentenceCase', () => {
  it.each`
    str                     | expected
    ${'title'}              | ${'Title'}
    ${'camelCasedExample'}  | ${'Camel cased example'}
    ${'snake_case_example'} | ${'Snake case example'}
    ${'id'}                 | ${'ID'}
    ${'iid'}                | ${'IID'}
  `('returns $expected for $str', ({ str, expected }) => {
    expect(toSentenceCase(str)).toBe(expected);
  });
});

describe('relativeNamespace', () => {
  it.each`
    source                       | target                       | expected
    ${'gitlab-org/gitlab-shell'} | ${'gitlab-org/gitlab-test'}  | ${'gitlab-test'}
    ${'gitlab-org/gitlab-shell'} | ${'gitlab-org/gitlab-shell'} | ${''}
    ${'gitlab-org/gitlab-shell'} | ${'gitlab-org'}              | ${'gitlab-org'}
    ${'group/subgroup/project'}  | ${'group/subgroup/project'}  | ${''}
    ${'group/subgroup/project'}  | ${'group/subgroup/project2'} | ${'project2'}
    ${'group/subgroup/project'}  | ${'group/subgroup2/project'} | ${'subgroup2/project'}
    ${'group/subgroup/project'}  | ${'group/subgroup'}          | ${'group/subgroup'}
    ${'group/subgroup/project'}  | ${'group'}                   | ${'group'}
    ${''}                        | ${'group/subgroup/project'}  | ${'group/subgroup/project'}
  `('returns $expected for $source and $target', ({ source, target, expected }) => {
    expect(relativeNamespace(source, target)).toBe(expected);
  });
});

describe('GLQL query source', () => {
  const query = 'type = Issue AND state = opened';
  const wrappedQuery = `\`\`\`glql\n${query}\n\`\`\``;

  describe('wrapQueryInGlqlBlock', () => {
    it('wraps the query in a fenced glql block', () => {
      expect(wrapQueryInGlqlBlock(query)).toBe(wrappedQuery);
    });
  });

  describe('copyQuerySource', () => {
    it('copies the wrapped query to the clipboard', () => {
      copyQuerySource(query);

      expect(copyToClipboard).toHaveBeenCalledWith(wrappedQuery, document.body);
    });

    it('copies from the given container', () => {
      const container = document.createElement('div');

      copyQuerySource(query, container);

      expect(copyToClipboard).toHaveBeenCalledWith(wrappedQuery, container);
    });
  });
});
