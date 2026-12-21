import {
  humanizeRule,
  humanizeRules,
} from 'ee/security_orchestration/components/policy_drawer/dependency_firewall/utils';

describe('humanizeRule', () => {
  describe('license rule', () => {
    it('returns the license subheader and deny-allow items for a denied rule', () => {
      const rule = { type: 'license', denied: [{ name: 'GPL-3.0' }] };

      expect(humanizeRule(rule)).toMatchObject({
        subheader:
          'This policy applies when the license for a dependency matches any of the following criteria:',
        isDenied: true,
        items: [{ license: { text: 'GPL-3.0', value: 'GPL-3.0' }, exceptions: [] }],
      });
    });

    describe('when denied is absent', () => {
      let rule;

      beforeEach(() => {
        rule = { type: 'license', allowed: [{ name: 'MIT' }] };
      });

      it('uses the allowed list', () => {
        expect(humanizeRule(rule)).toMatchObject({
          isDenied: false,
          items: [{ license: { text: 'MIT' } }],
        });
      });
    });

    it('associates exceptions with every item in the rule', () => {
      const rule = {
        type: 'license',
        denied: [{ name: 'GPL-3.0' }],
        exceptions: [{ purl: 'pkg:npm/known-gpl-package@1.0.0' }],
      };

      expect(humanizeRule(rule).items[0].exceptions).toEqual(['pkg:npm/known-gpl-package@1.0.0']);
    });

    describe('when rule.type is missing', () => {
      let rule;

      beforeEach(() => {
        rule = { denied: [{ name: 'GPL-3.0' }] };
      });

      it('falls back to license rendering', () => {
        expect(humanizeRule(rule)).toMatchObject({ items: [{ license: { text: 'GPL-3.0' } }] });
      });
    });

    describe('when rule.type is null', () => {
      let rule;

      beforeEach(() => {
        rule = { type: null, denied: [{ name: 'GPL-3.0' }] };
      });

      it('falls back to license rendering', () => {
        expect(humanizeRule(rule)).toMatchObject({ items: [{ license: { text: 'GPL-3.0' } }] });
      });
    });

    it('treats a null exceptions key (bare `exceptions:` in hand-edited YAML) as empty', () => {
      const rule = { type: 'license', denied: [{ name: 'GPL-3.0' }], exceptions: null };

      expect(() => humanizeRule(rule)).not.toThrow();
      expect(humanizeRule(rule).items[0].exceptions).toEqual([]);
    });
  });

  describe('unrecognized rule type', () => {
    it('returns a placeholder instead of misreading the data as a license rule', () => {
      const rule = { type: 'unknown_rule', denied: [{ value: 90, interval: 'day' }] };

      expect(humanizeRule(rule)).toEqual({
        subheader: "This policy applies to a rule type that can't be displayed yet.",
      });
    });
  });

  describe('malicious rule', () => {
    it('returns the malicious subheader with no items or criteria list', () => {
      const rule = { type: 'malicious', denied: [{ is_malicious: true }] };

      expect(humanizeRule(rule)).toEqual({
        subheader: 'This policy applies when a dependency is flagged as malicious.',
      });
    });

    describe('when exceptions are present', () => {
      let rule;

      beforeEach(() => {
        rule = {
          type: 'malicious',
          denied: [{ is_malicious: true }],
          exceptions: [{ purl: 'pkg:npm/known-safe-package@1.0.0' }],
        };
      });

      it('mentions exceptions in the subheader', () => {
        expect(humanizeRule(rule).subheader).toBe(
          'This policy applies when a dependency is flagged as malicious, except for: pkg:npm/known-safe-package@1.0.0.',
        );
      });
    });
  });

  describe('risk_severity rule', () => {
    it('returns one criteria line per severity/threshold pair, using strict "more than" wording', () => {
      const rule = {
        type: 'risk_severity',
        denied: [
          { severity: 'high', threshold: 80 },
          { severity: 'critical', threshold: 90 },
        ],
      };

      expect(humanizeRule(rule)).toEqual({
        subheader:
          'This policy applies when the risk severity for a dependency matches any of the following criteria:',
        criteriaList: [
          'Risk severity is high with a risk score of more than 80.',
          'Risk severity is critical with a risk score of more than 90.',
        ],
      });
    });

    describe('when exceptions are present', () => {
      let rule;

      beforeEach(() => {
        rule = {
          type: 'risk_severity',
          denied: [{ severity: 'high', threshold: 80 }],
          exceptions: [{ purl: 'pkg:npm/known-safe-package@1.0.0' }],
        };
      });

      it('appends an exceptions criteria line', () => {
        expect(humanizeRule(rule).criteriaList).toEqual([
          'Risk severity is high with a risk score of more than 80.',
          'Except for: pkg:npm/known-safe-package@1.0.0.',
        ]);
      });
    });
  });

  describe('package_version rule', () => {
    const rule = {
      type: 'package_version',
      denied: [
        {
          name: 'lodash',
          version: '4.17.20',
          reason: 'Known CVE',
          reference_link: 'https://example.com/advisory',
        },
      ],
      allowed: [{ name: 'react', version: '>=1.0.0 <2.0.0' }],
    };

    describe('when packageVersionEnabled is true', () => {
      it('returns the denied and allowed entries with camelCased reference links', () => {
        expect(humanizeRule(rule, { packageVersionEnabled: true })).toEqual({
          deniedPackages: [
            {
              name: 'lodash',
              version: '4.17.20',
              reason: 'Known CVE',
              referenceLink: 'https://example.com/advisory',
            },
          ],
          allowedPackages: [
            {
              name: 'react',
              version: '>=1.0.0 <2.0.0',
              reason: undefined,
              referenceLink: undefined,
            },
          ],
        });
      });

      it('returns an empty allowed list for a denied-only rule', () => {
        const deniedOnly = { type: 'package_version', denied: rule.denied };

        expect(humanizeRule(deniedOnly, { packageVersionEnabled: true }).allowedPackages).toEqual(
          [],
        );
      });
    });

    describe('when packageVersionEnabled is not set', () => {
      it('returns the placeholder', () => {
        expect(humanizeRule(rule)).toEqual({
          subheader: "This policy applies to a rule type that can't be displayed yet.",
        });
      });
    });
  });

  describe('age rule', () => {
    const humanizeAgeRule = (rule) =>
      humanizeRule({ type: 'age', ...rule }, { ageRuleEnabled: true });

    it('returns the global limit as the subheader', () => {
      expect(humanizeAgeRule({ denied: [{ newer_than: 3 }] })).toEqual({
        subheader: 'Filter out versions published less than 3 days ago.',
        criteriaList: [],
      });
    });

    it('uses the singular for a one-day limit', () => {
      expect(humanizeAgeRule({ denied: [{ newer_than: 1 }] }).subheader).toBe(
        'Filter out versions published less than 1 day ago.',
      );
    });

    it('returns one criteria line per group of ecosystems that share a limit', () => {
      const rule = {
        denied: [
          { newer_than: 3 },
          { newer_than: 7, purl_type: 'maven' },
          { newer_than: 14, purl_type: 'pypi' },
          { newer_than: 7, purl_type: 'npm' },
        ],
      };

      expect(humanizeAgeRule(rule).criteriaList).toEqual([
        'Maven, npm: published less than 7 days ago.',
        'PyPI: published less than 14 days ago.',
      ]);
    });

    describe('when there is no global limit', () => {
      let rule;

      beforeEach(() => {
        rule = { denied: [{ newer_than: 7, purl_type: 'maven' }] };
      });

      it('introduces the ecosystem limits', () => {
        expect(humanizeAgeRule(rule)).toEqual({
          subheader: 'Filter out versions in these ecosystems:',
          criteriaList: ['Maven: published less than 7 days ago.'],
        });
      });
    });

    it('shows a package type without a label as written', () => {
      const rule = { denied: [{ newer_than: 7, purl_type: 'hex' }] };

      expect(humanizeAgeRule(rule).criteriaList).toEqual(['hex: published less than 7 days ago.']);
    });

    describe('when exceptions are present', () => {
      let rule;

      beforeEach(() => {
        rule = {
          denied: [{ newer_than: 3 }],
          exceptions: [{ purl: 'pkg:npm/lodash@4.17.21' }],
        };
      });

      it('appends an exceptions criteria line', () => {
        expect(humanizeAgeRule(rule).criteriaList).toEqual(['Except for: pkg:npm/lodash@4.17.21.']);
      });
    });

    describe('when ageRuleEnabled is not set', () => {
      it('returns the placeholder', () => {
        expect(humanizeRule({ type: 'age', denied: [{ newer_than: 3 }] })).toEqual({
          subheader: "This policy applies to a rule type that can't be displayed yet.",
        });
      });
    });
  });

  it('shows the fallback subheader for the removed vulnerability rule type', () => {
    const rule = { type: 'vulnerability', denied: [{ severity: 'critical' }] };

    expect(humanizeRule(rule)).toEqual({
      subheader: "This policy applies to a rule type that can't be displayed yet.",
    });
  });
});

describe('humanizeRules', () => {
  it('keys each rule by its content so identical types at the same index still differ', () => {
    const ruleA = { type: 'license', denied: [{ name: 'GPL-3.0' }] };
    const ruleB = { type: 'license', denied: [{ name: 'MIT' }] };

    const [keyA] = humanizeRules([ruleA]).map((rule) => rule.key);
    const [keyB] = humanizeRules([ruleB]).map((rule) => rule.key);

    expect(keyA).not.toBe(keyB);
  });

  it('passes options through to each rule', () => {
    const rules = [{ type: 'package_version', denied: [{ name: 'lodash', version: '1.*' }] }];

    expect(humanizeRules(rules, { packageVersionEnabled: true })[0].deniedPackages).toEqual([
      { name: 'lodash', version: '1.*', reason: undefined, referenceLink: undefined },
    ]);
  });

  it('returns an empty array for no rules', () => {
    expect(humanizeRules()).toEqual([]);
  });

  describe('when rules is explicitly null', () => {
    it('does not throw', () => {
      expect(humanizeRules(null)).toEqual([]);
    });
  });

  it('blanks out a repeated identical subheader for consecutive same-type rules', () => {
    const rules = [
      { type: 'license', denied: [{ name: 'GPL-3.0' }] },
      { type: 'license', allowed: [{ name: 'MIT' }] },
    ];

    expect(humanizeRules(rules).map((rule) => rule.subheader)).toEqual([
      'This policy applies when the license for a dependency matches any of the following criteria:',
      '',
    ]);
  });

  describe('when a rule subheader differs from the previous rule', () => {
    let subheaders;

    beforeEach(() => {
      const rules = [
        { type: 'license', denied: [{ name: 'GPL-3.0' }] },
        { type: 'malicious', denied: [{ is_malicious: true }] },
      ];

      subheaders = humanizeRules(rules).map((rule) => rule.subheader);
    });

    it('does not blank the subheader', () => {
      expect(subheaders[0]).not.toBe('');
      expect(subheaders[1]).not.toBe('');
    });
  });

  it('re-shows a subheader that repeats non-consecutively', () => {
    const rules = [
      { type: 'license', denied: [{ name: 'GPL-3.0' }] },
      { type: 'malicious', denied: [{ is_malicious: true }] },
      { type: 'license', allowed: [{ name: 'MIT' }] },
    ];

    const subheaders = humanizeRules(rules).map((rule) => rule.subheader);

    expect(subheaders[0]).not.toBe('');
    expect(subheaders[2]).not.toBe('');
  });

  it('does not blank a repeated subheader for rule types with no items or criteriaList to fall back on', () => {
    const rules = [
      { type: 'malicious', denied: [{ is_malicious: true }] },
      { type: 'malicious', denied: [{ is_malicious: true }] },
    ];

    const humanized = humanizeRules(rules);

    expect(humanized[0].subheader).not.toBe('');
    expect(humanized[1].subheader).not.toBe('');
  });

  it('does not blank a repeated placeholder subheader for consecutive unrecognized rule types', () => {
    const rules = [
      { type: 'unknown_rule', denied: [{ value: 30, interval: 'day' }] },
      { type: 'unknown_rule', denied: [{ value: 90, interval: 'day' }] },
    ];

    const humanized = humanizeRules(rules);

    expect(humanized[0].subheader).not.toBe('');
    expect(humanized[1].subheader).not.toBe('');
  });
});
