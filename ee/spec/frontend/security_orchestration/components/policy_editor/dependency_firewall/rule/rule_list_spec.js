import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import RuleList from 'ee/security_orchestration/components/policy_editor/dependency_firewall/rule/rule_list.vue';
import FixedRuleCard from 'ee/security_orchestration/components/policy_editor/dependency_firewall/components/fixed_rule_card.vue';

describe('RuleList', () => {
  let wrapper;

  const createWrapper = (
    rules = [],
    features = { dependency_firewall_package_version: true, dependency_firewall_age_rule: true },
  ) => {
    wrapper = shallowMountExtended(RuleList, { propsData: { rules }, provide: { features } });
  };

  const findAllCards = () => wrapper.findAllComponents(FixedRuleCard);
  const findCard = (type) => findAllCards().wrappers.find((card) => card.props('type') === type);
  const cardTypes = () => findAllCards().wrappers.map((card) => card.props('type'));

  it('renders malicious, risk_severity, license, package_version, and age cards in order', () => {
    createWrapper();

    expect(cardTypes()).toEqual([
      'malicious',
      'risk_severity',
      'license',
      'package_version',
      'package_version',
      'age',
    ]);
  });

  describe('when dependencyFirewallPackageVersion is disabled', () => {
    it('hides the package_version card', () => {
      createWrapper([], { dependency_firewall_package_version: false });

      expect(cardTypes()).toEqual(['malicious', 'risk_severity', 'license']);
    });

    it('keeps a package_version rule when another rule changes', () => {
      const packageVersionRule = { type: 'package_version', denied: [{ name: 'a', version: '1' }] };
      createWrapper([packageVersionRule], { dependency_firewall_package_version: false });

      findCard('license').vm.$emit('toggle', {
        checked: true,
        draftRule: { type: 'license', denied: [] },
      });

      expect(wrapper.emitted('changed')[0][0]).toEqual([
        packageVersionRule,
        { type: 'license', denied: [] },
      ]);
    });
  });

  describe('when dependencyFirewallAgeRule is disabled', () => {
    beforeEach(() => {
      createWrapper([], { dependency_firewall_package_version: true });
    });

    it('hides the age card', () => {
      expect(findCard('age')).toBeUndefined();
    });
  });

  describe('age card', () => {
    const ageRule = { type: 'age', denied: [{ newer_than: 3 }] };
    const licenseRule = { type: 'license', denied: [] };

    it('labels the card "Package age"', () => {
      createWrapper();

      expect(findCard('age').props('label')).toBe('Package age');
    });

    it('passes the age rule to the card', () => {
      createWrapper([ageRule]);

      expect(findCard('age').props('rule')).toEqual(ageRule);
    });

    describe('when the card is toggled on', () => {
      beforeEach(() => {
        createWrapper([licenseRule]);
        findCard('age').vm.$emit('toggle', { checked: true, draftRule: ageRule });
      });

      it('adds the draft rule', () => {
        expect(wrapper.emitted('changed')[0][0]).toEqual([licenseRule, ageRule]);
      });
    });

    describe('when the card is toggled off', () => {
      beforeEach(() => {
        createWrapper([licenseRule, ageRule]);
        findCard('age').vm.$emit('toggle', { checked: false });
      });

      it('removes the age rule', () => {
        expect(wrapper.emitted('changed')[0][0]).toEqual([licenseRule]);
      });
    });

    describe('when the card emits changed', () => {
      const updatedRule = { type: 'age', denied: [{ newer_than: 7 }] };

      beforeEach(() => {
        createWrapper([ageRule, licenseRule]);
        findCard('age').vm.$emit('changed', updatedRule);
      });

      it('updates the rule in place', () => {
        expect(wrapper.emitted('changed')[0][0]).toEqual([updatedRule, licenseRule]);
      });
    });
  });

  it('labels the risk_severity card "Known vulnerabilities"', () => {
    createWrapper();

    expect(findCard('risk_severity').props('label')).toBe('Known vulnerabilities');
  });

  it('marks only malicious as recommended', () => {
    createWrapper([]);

    expect(findCard('malicious').props('recommended')).toBe(true);
    expect(findCard('risk_severity').props('recommended')).toBe(false);
    expect(findCard('license').props('recommended')).toBe(false);
    expect(findCard('package_version').props('recommended')).toBe(false);
  });

  it('labels the package_version card "Deny packages"', () => {
    createWrapper([]);

    expect(findCard('package_version').props('label')).toBe('Deny packages');
  });

  describe('package_version deny and allow cards', () => {
    const denied = [{ name: 'lodash', version: '4.17.20' }];
    const allowed = [{ name: 'left-pad', version: '1.3.0' }];
    const licenseRule = { type: 'license', denied: [{ name: 'MIT' }] };

    const findDenyCard = () => wrapper.findComponentByTestId('deny-packages-card');
    const findAllowCard = () => wrapper.findComponentByTestId('allow-packages-card');
    const emittedRules = () => wrapper.emitted('changed')[0][0];

    it('labels each card and tells it which list it edits', () => {
      createWrapper();

      expect(findDenyCard().props()).toMatchObject({ label: 'Deny packages', list: 'denied' });
      expect(findAllowCard().props()).toMatchObject({ label: 'Allow packages', list: 'allowed' });
    });

    it.each`
      rule                                            | denyChecked | allowChecked
      ${{ type: 'package_version', denied }}          | ${true}     | ${false}
      ${{ type: 'package_version', allowed }}         | ${false}    | ${true}
      ${{ type: 'package_version', denied, allowed }} | ${true}     | ${true}
    `(
      'passes the rule only to the cards whose list it has: $rule',
      ({ rule, denyChecked, allowChecked }) => {
        createWrapper([rule]);

        expect(findDenyCard().props('rule')).toEqual(denyChecked ? rule : null);
        expect(findAllowCard().props('rule')).toEqual(allowChecked ? rule : null);
      },
    );

    describe('when the allow card is checked and the rule has a denied list', () => {
      beforeEach(() => {
        createWrapper([licenseRule, { type: 'package_version', denied }]);
        findAllowCard().vm.$emit('toggle', {
          checked: true,
          draftRule: { type: 'package_version', allowed },
        });
      });

      it('adds the allowed list to the existing rule', () => {
        expect(emittedRules()).toEqual([licenseRule, { type: 'package_version', denied, allowed }]);
      });
    });

    describe('when the allow card is checked and there is no rule', () => {
      beforeEach(() => {
        createWrapper([licenseRule]);
        findAllowCard().vm.$emit('toggle', {
          checked: true,
          draftRule: { type: 'package_version', denied, allowed },
        });
      });

      it('adds a rule with only the checked list', () => {
        expect(emittedRules()).toEqual([licenseRule, { type: 'package_version', allowed }]);
      });
    });

    describe('when the deny card is unchecked and the rule has both lists', () => {
      beforeEach(() => {
        createWrapper([{ type: 'package_version', denied, allowed }]);
        findDenyCard().vm.$emit('toggle', { checked: false });
      });

      it('removes only the denied list', () => {
        expect(emittedRules()).toEqual([{ type: 'package_version', allowed }]);
      });
    });

    describe('when the last list is unchecked', () => {
      beforeEach(() => {
        createWrapper([licenseRule, { type: 'package_version', allowed }]);
        findAllowCard().vm.$emit('toggle', { checked: false });
      });

      it('removes the rule', () => {
        expect(emittedRules()).toEqual([licenseRule]);
      });
    });

    describe('when the allow card changes', () => {
      beforeEach(() => {
        createWrapper([{ type: 'package_version', denied, allowed }]);
        findAllowCard().vm.$emit('changed', { type: 'package_version', denied, allowed: [] });
      });

      it('updates the rule in place', () => {
        expect(emittedRules()).toEqual([{ type: 'package_version', denied, allowed: [] }]);
      });
    });
  });

  describe.each`
    firstCard                | firstList    | secondCard               | secondList
    ${'deny-packages-card'}  | ${'denied'}  | ${'allow-packages-card'} | ${'allowed'}
    ${'allow-packages-card'} | ${'allowed'} | ${'deny-packages-card'}  | ${'denied'}
  `(
    'with both cards mounted and $firstList enabled first',
    ({ firstCard, firstList, secondCard, secondList }) => {
      const findCheckbox = (card) => wrapper.findByTestId(card).findByRole('checkbox');
      const findName = (card) =>
        wrapper.findByTestId(card).findByRole('textbox', { name: 'Package name' });
      const findVersion = (card) =>
        wrapper.findByTestId(card).findByRole('textbox', { name: 'Package version' });
      const emittedRules = () => wrapper.findComponent(RuleList).emitted('changed').at(-1)[0];

      beforeEach(async () => {
        wrapper = mountExtended(
          {
            components: { RuleList },
            data() {
              return { rules: [] };
            },
            template: '<rule-list :rules="rules" @changed="rules = $event" />',
          },
          {
            attachTo: document.body,
            provide: { features: { dependency_firewall_package_version: true } },
            stubs: {
              LicenseRuleBuilder: true,
              MaliciousRuleBuilder: true,
              RiskSeverityRuleBuilder: true,
            },
          },
        );

        await findCheckbox(firstCard).setChecked(true);
        await findName(firstCard).setValue('lodash');
        await findVersion(firstCard).setValue('4.17.20');
        await findCheckbox(secondCard).setChecked(true);
        await findName(secondCard).setValue('left-pad');
        await findVersion(secondCard).setValue('1.3.0');
      });

      it('preserves both lists across consecutive edits', async () => {
        await findVersion(firstCard).setValue('4.17.21');
        await findName(secondCard).setValue('koa');

        expect(emittedRules()).toEqual([
          {
            id: expect.any(String),
            type: 'package_version',
            [firstList]: [{ name: 'lodash', version: '4.17.21' }],
            [secondList]: [{ name: 'koa', version: '1.3.0' }],
          },
        ]);
      });

      it('restores an edited draft without overwriting changes in the other card', async () => {
        await findCheckbox(firstCard).setChecked(false);
        await findVersion(firstCard).setValue('4.17.21');
        await findName(secondCard).setValue('koa');

        expect(emittedRules()).toEqual([
          {
            id: expect.any(String),
            type: 'package_version',
            [secondList]: [{ name: 'koa', version: '1.3.0' }],
          },
        ]);

        await findCheckbox(firstCard).setChecked(true);

        expect(findVersion(firstCard).element.value).toBe('4.17.21');
        expect(findName(secondCard).element.value).toBe('koa');
        expect(emittedRules()).toEqual([
          {
            id: expect.any(String),
            type: 'package_version',
            [firstList]: [{ name: 'lodash', version: '4.17.21' }],
            [secondList]: [{ name: 'koa', version: '1.3.0' }],
          },
        ]);
      });

      it('restores only the checked list after removing the shared rule', async () => {
        await findCheckbox(firstCard).setChecked(false);
        await findCheckbox(secondCard).setChecked(false);

        expect(emittedRules()).toEqual([]);

        await findCheckbox(firstCard).setChecked(true);

        expect(findCheckbox(secondCard).element.checked).toBe(false);
        expect(emittedRules()).toEqual([
          {
            id: expect.any(String),
            type: 'package_version',
            [firstList]: [{ name: 'lodash', version: '4.17.20' }],
          },
        ]);
      });
    },
  );

  it('passes each rule from the array to its matching card', () => {
    const licenseRule = { type: 'license', denied: [{ name: 'GPL-3.0' }] };
    createWrapper([licenseRule]);

    expect(findCard('license').props('rule')).toEqual(licenseRule);
    expect(findCard('malicious').props('rule')).toBeNull();
  });

  it('adds a rule when a card is toggled on', () => {
    createWrapper([]);

    findCard('license').vm.$emit('toggle', {
      checked: true,
      draftRule: { type: 'license', denied: [] },
    });

    expect(wrapper.emitted('changed')[0][0]).toEqual([{ type: 'license', denied: [] }]);
  });

  it('removes a rule when its card is toggled off', () => {
    const licenseRule = { type: 'license', denied: [] };
    const maliciousRule = { type: 'malicious', denied: [{ is_malicious: true }] };
    createWrapper([licenseRule, maliciousRule]);

    findCard('license').vm.$emit('toggle', { checked: false });

    expect(wrapper.emitted('changed')[0][0]).toEqual([maliciousRule]);
  });

  it('updates a rule in place when its card emits changed', () => {
    createWrapper([{ type: 'license', denied: [] }]);

    findCard('license').vm.$emit('changed', { type: 'license', denied: [{ name: 'MIT' }] });

    expect(wrapper.emitted('changed')[0][0]).toEqual([
      { type: 'license', denied: [{ name: 'MIT' }] },
    ]);
  });
});
