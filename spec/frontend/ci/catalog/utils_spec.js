import {
  TAB_NAME,
  VERIFICATION_LEVEL_GITLAB_MAINTAINED,
  VERIFICATION_LEVEL_GITLAB_MAINTAINED_BADGE_TEXT,
  VERIFICATION_LEVEL_GITLAB_PARTNER_MAINTAINED_BADGE_TEXT,
} from '~/ci/catalog/constants';
import {
  listFromQuery,
  filtersKeyFromQuery,
  mergeQuery,
  orgVerificationLevel,
  stringFromQuery,
  verificationLevelFromText,
  verificationLevelToEnum,
  tabFromQuery,
  toListResource,
  toVersionItem,
} from '~/ci/catalog/utils';

describe('CI catalog utils', () => {
  describe('tabFromQuery', () => {
    it.each`
      query                           | expected
      ${{ tab: 'organization' }}      | ${TAB_NAME.organization}
      ${{ tab: 'gitlab_maintained' }} | ${TAB_NAME.gitlabMaintained}
      ${{ tab: 'namespaces' }}        | ${TAB_NAME.namespaces}
      ${{ tab: 'analytics' }}         | ${TAB_NAME.analytics}
      ${{ tab: 'all' }}               | ${null}
      ${{}}                           | ${null}
    `('returns $expected for $query', ({ query, expected }) => {
      expect(tabFromQuery(query)).toBe(expected);
    });
  });

  describe('orgVerificationLevel', () => {
    beforeEach(() => {
      window.gon = { dot_com: true };
    });

    afterEach(() => {
      window.gon = {};
    });

    it('keeps a level the organization tab can filter by', () => {
      expect(orgVerificationLevel(VERIFICATION_LEVEL_GITLAB_PARTNER_MAINTAINED_BADGE_TEXT)).toBe(
        VERIFICATION_LEVEL_GITLAB_PARTNER_MAINTAINED_BADGE_TEXT,
      );
    });

    it.each`
      text
      ${VERIFICATION_LEVEL_GITLAB_MAINTAINED_BADGE_TEXT}
      ${'Unknown level'}
      ${null}
    `('drops $text', ({ text }) => {
      expect(orgVerificationLevel(text)).toBeNull();
    });
  });

  describe('verificationLevelFromText', () => {
    beforeEach(() => {
      window.gon = { dot_com: true };
    });

    afterEach(() => {
      window.gon = {};
    });

    it.each`
      text                                                       | expected
      ${VERIFICATION_LEVEL_GITLAB_MAINTAINED_BADGE_TEXT}         | ${VERIFICATION_LEVEL_GITLAB_MAINTAINED_BADGE_TEXT}
      ${VERIFICATION_LEVEL_GITLAB_PARTNER_MAINTAINED_BADGE_TEXT} | ${VERIFICATION_LEVEL_GITLAB_PARTNER_MAINTAINED_BADGE_TEXT}
      ${'Unknown level'}                                         | ${null}
      ${null}                                                    | ${null}
    `('returns $expected for $text', ({ text, expected }) => {
      expect(verificationLevelFromText(text)).toBe(expected);
    });
  });

  describe('verificationLevelToEnum', () => {
    beforeEach(() => {
      window.gon = { dot_com: true };
    });

    afterEach(() => {
      window.gon = {};
    });

    it.each`
      text                                               | expected
      ${VERIFICATION_LEVEL_GITLAB_MAINTAINED_BADGE_TEXT} | ${VERIFICATION_LEVEL_GITLAB_MAINTAINED}
      ${'Unknown level'}                                 | ${null}
      ${null}                                            | ${null}
    `('returns $expected for $text', ({ text, expected }) => {
      expect(verificationLevelToEnum(text)).toBe(expected);
    });
  });

  describe('stringFromQuery', () => {
    it.each`
      value            | expected
      ${'sast'}        | ${'sast'}
      ${['sast', 'x']} | ${'sast'}
      ${''}            | ${null}
      ${undefined}     | ${null}
    `('returns $expected for $value', ({ value, expected }) => {
      expect(stringFromQuery(value)).toBe(expected);
    });
  });

  describe('listFromQuery', () => {
    it.each`
      value           | expected
      ${'a,b'}        | ${['a', 'b']}
      ${['a', 'b,c']} | ${['a', 'b', 'c']}
      ${'a,,b'}       | ${['a', 'b']}
      ${undefined}    | ${[]}
    `('returns $expected for $value', ({ value, expected }) => {
      expect(listFromQuery(value)).toEqual(expected);
    });
  });

  describe('mergeQuery', () => {
    it('adds the params and drops empty values', () => {
      expect(
        mergeQuery({ tab: 'organization', search: 'old' }, { search: null, topics: 'a,b' }),
      ).toEqual({ tab: 'organization', topics: 'a,b' });
    });

    it('drops an empty search from the URL', () => {
      expect(mergeQuery({ search: '' }, { tab: 'organization' })).toEqual({ tab: 'organization' });
    });
  });

  describe('filtersKeyFromQuery', () => {
    it('ignores the tab', () => {
      expect(filtersKeyFromQuery({ search: 'a', tab: 'organization' })).toBe(
        filtersKeyFromQuery({ search: 'a' }),
      );
    });

    it('changes with a GitLab-maintained verification level', () => {
      window.gon = { dot_com: true };

      expect(
        filtersKeyFromQuery({
          verification_level: VERIFICATION_LEVEL_GITLAB_MAINTAINED_BADGE_TEXT,
        }),
      ).not.toBe(filtersKeyFromQuery({}));

      window.gon = {};
    });

    it('treats repeated and comma-separated topics the same', () => {
      expect(filtersKeyFromQuery({ topics: ['a', 'b'] })).toBe(
        filtersKeyFromQuery({ topics: 'a,b' }),
      );
    });
  });

  describe('toListResource', () => {
    const node = {
      id: 'gid://gitlab/Ci::Catalog::BundledResource/1',
      name: 'SAST',
      description: 'Static application security testing',
      fullPath: 'components/sast',
      latestReleasedAt: '2026-02-01T00:00:00Z',
      latestVersionName: '5.2.0',
      versions: { nodes: [{ components: { nodes: [{ name: 'sast' }] } }] },
    };

    it('maps a bundled resource to the list shape', () => {
      expect(toListResource(node)).toEqual({
        id: node.id,
        name: 'SAST',
        description: node.description,
        fullPath: 'components/sast',
        webPath: 'components/sast',
        verificationLevel: VERIFICATION_LEVEL_GITLAB_MAINTAINED,
        icon: null,
        versions: {
          nodes: [
            {
              name: '5.2.0',
              path: null,
              releasedAt: node.latestReleasedAt,
              author: null,
              components: { nodes: [{ name: 'sast' }] },
            },
          ],
        },
      });
    });

    it('returns no versions for an unreleased resource', () => {
      expect(toListResource({ ...node, latestReleasedAt: null }).versions).toEqual({ nodes: [] });
    });

    it('returns no components for a version without them', () => {
      const [version] = toListResource({ ...node, versions: { nodes: [] } }).versions.nodes;

      expect(version.components).toEqual({ nodes: [] });
    });
  });

  describe('toVersionItem', () => {
    it('maps a bundled version to a version selector item', () => {
      expect(
        toVersionItem({
          id: 'gid://gitlab/Ci::Catalog::BundledResources::Version/1',
          name: '5.2.0',
          releasedAt: '2026-02-01T12:00:00Z',
        }),
      ).toEqual({
        value: 'gid://gitlab/Ci::Catalog::BundledResources::Version/1',
        text: '5.2.0',
        releasedAt: '2026-02-01',
      });
    });

    it('leaves out the release date of a version without one', () => {
      expect(
        toVersionItem({
          id: 'gid://gitlab/Ci::Catalog::BundledResources::Version/1',
          name: '5.2.0',
          releasedAt: null,
        }).releasedAt,
      ).toBeNull();
    });
  });
});
