import {
  isDefinedHere,
  sourcePath,
  toPackageRules,
} from 'ee/dependency_firewall/package_rules_utils';

const entry = (name, version, extra = {}) => ({
  name,
  version,
  reason: null,
  referenceLink: null,
  ...extra,
});

const rule = ({ id, enabled = true, packageVersionEntries = null, ...rest }) => ({
  id,
  enabled,
  policyName: `Policy ${id}`,
  source: { namespace: { fullPath: 'acme' } },
  sourceRelationship: 'DIRECT',
  packageVersionEntries,
  ...rest,
});

describe('package rules utils', () => {
  describe('toPackageRules', () => {
    describe('without rule activity', () => {
      it.each([undefined, null])('returns an empty list for %s', (ruleActivity) => {
        expect(toPackageRules(ruleActivity)).toEqual([]);
      });
    });

    it('lists one row per entry of enabled policies only, sorted by name then version number', () => {
      const rows = toPackageRules([
        rule({
          id: 'r1',
          packageVersionEntries: [
            entry('lodash', '4.17.21'),
            entry('left-pad', '1.3.0', { reason: 'CVE', referenceLink: 'https://example.com' }),
          ],
        }),
        rule({
          id: 'r2',
          packageVersionEntries: [entry('lodash', '4.17.20'), entry('lodash', '4.17.9')],
        }),
        rule({ id: 'r3', enabled: false, packageVersionEntries: [entry('faker', '6.6.6')] }),
        rule({ id: 'r4' }),
      ]);

      expect(rows.map(({ name, version }) => `${name}@${version}`)).toEqual([
        'left-pad@1.3.0',
        'lodash@4.17.9',
        'lodash@4.17.20',
        'lodash@4.17.21',
      ]);
      expect(rows[0]).toEqual({
        id: 'r1:1',
        rule: 'deny',
        name: 'left-pad',
        version: '1.3.0',
        reason: 'CVE',
        referenceLink: 'https://example.com',
        policyName: 'Policy r1',
        source: { namespace: { fullPath: 'acme' } },
        sourceRelationship: 'DIRECT',
      });
    });

    describe('with allowed entries', () => {
      let rows;

      beforeEach(() => {
        rows = toPackageRules([
          rule({
            id: 'r1',
            packageVersionEntries: [entry('lodash', '4.17.20')],
            allowedPackageVersionEntries: [entry('lodash', '4.17.21', { reason: 'Approved' })],
          }),
          rule({ id: 'r2', allowedPackageVersionEntries: [entry('axios', '1.7.4')] }),
          rule({
            id: 'r3',
            enabled: false,
            allowedPackageVersionEntries: [entry('faker', '6.6.6')],
          }),
        ]);
      });

      it('lists denied and allowed entries of enabled policies together', () => {
        expect(rows.map(({ id, rule: kind, name }) => [id, kind, name])).toEqual([
          ['r2:allowed:0', 'allow', 'axios'],
          ['r1:0', 'deny', 'lodash'],
          ['r1:allowed:0', 'allow', 'lodash'],
        ]);
      });

      it('keeps the reason of an allowed entry', () => {
        expect(rows[2]).toMatchObject({ version: '4.17.21', reason: 'Approved' });
      });
    });

    describe('with the same package version in several policies', () => {
      it('sorts denied entries above allowed ones, then by policy name', () => {
        const rows = toPackageRules([
          rule({ id: 'r3', allowedPackageVersionEntries: [entry('flatmap-stream', '0.1.1')] }),
          rule({ id: 'r2', packageVersionEntries: [entry('flatmap-stream', '0.1.1')] }),
          rule({ id: 'r1', allowedPackageVersionEntries: [entry('flatmap-stream', '0.1.1')] }),
        ]);

        expect(rows.map(({ rule: kind, policyName }) => [kind, policyName])).toEqual([
          ['deny', 'Policy r2'],
          ['allow', 'Policy r1'],
          ['allow', 'Policy r3'],
        ]);
      });
    });
  });

  describe('isDefinedHere', () => {
    it.each`
      sourceRelationship  | expected
      ${'DIRECT'}         | ${true}
      ${'INHERITED_ONLY'} | ${false}
      ${'DESCENDANT'}     | ${false}
    `('returns $expected for $sourceRelationship', ({ sourceRelationship, expected }) => {
      expect(isDefinedHere({ sourceRelationship })).toBe(expected);
    });
  });

  describe('sourcePath', () => {
    it.each`
      source                                   | expected
      ${{ project: { fullPath: 'acme/app' } }} | ${'acme/app'}
      ${{ namespace: { fullPath: 'acme' } }}   | ${'acme'}
      ${null}                                  | ${null}
    `('returns $expected', ({ source, expected }) => {
      expect(sourcePath(source)).toBe(expected);
    });
  });
});
