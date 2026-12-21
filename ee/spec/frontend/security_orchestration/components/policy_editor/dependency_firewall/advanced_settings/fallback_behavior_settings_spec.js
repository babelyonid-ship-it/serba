import { GlCard, GlSegmentedControl } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import FallbackBehaviorSettings from 'ee/security_orchestration/components/policy_editor/dependency_firewall/advanced_settings/fallback_behavior_settings.vue';
import FieldRow from 'ee/security_orchestration/components/policy_editor/dependency_firewall/components/field_row.vue';
import HelpPopover from '~/vue_shared/components/help_popover.vue';

describe('FallbackBehaviorSettings', () => {
  let wrapper;

  const createWrapper = ({ policy = {}, enforcementType = 'enforced', stubs = {} } = {}) => {
    wrapper = shallowMountExtended(FallbackBehaviorSettings, {
      propsData: { policy, enforcementType },
      stubs,
    });
  };

  const findRows = () =>
    wrapper
      .findAllComponents(FieldRow)
      .wrappers.map((row) => [
        row.props('label'),
        row.findComponent(GlSegmentedControl).props('value'),
      ]);
  const findWarnOnlyNote = () => wrapper.findByTestId('warn-only-note');
  const findError = () => wrapper.findByTestId('fallback-behavior-error');
  const findControl = (key) =>
    wrapper.findByTestId(`fallback-behavior-${key}`).findComponent(GlSegmentedControl);

  it('shows package, version and evaluation rows with their defaults', () => {
    createWrapper();

    expect(findRows()).toEqual([
      ['Package not in the database', 'allow'],
      ['Version not in the database', 'allow'],
      ['Evaluation failed', 'block'],
    ]);
  });

  it('titles the card with the section name', () => {
    createWrapper({ stubs: { GlCard } });

    expect(wrapper.find('h4').text()).toBe('When data is unavailable');
  });

  it('explains each row in a help popover', () => {
    createWrapper({
      policy: { rules: [{ type: 'license', denied: [] }] },
      stubs: { FieldRow },
    });

    expect(
      wrapper
        .findAllComponents(HelpPopover)
        .wrappers.map((popover) => [popover.props('ariaLabel'), popover.props('options').content]),
    ).toEqual([
      [
        'Package not in the database help',
        "A package the package metadata database has never seen, such as a private package. Checked first. A package that isn't in the database follows this row, whatever the other rows say.",
      ],
      [
        'Version not in the database help',
        "A version the database doesn't have yet, or that can't be read as a version.",
      ],
      ['License unknown help', 'A package with no license data, or a license listed as unknown.'],
      ['Evaluation failed help', "GitLab couldn't finish the check."],
    ]);
  });

  it('widens the label column so each label stays on one line with its help icon', () => {
    createWrapper();

    expect(
      wrapper.findAllComponents(FieldRow).wrappers.map((row) => row.props('wideLabel')),
    ).toEqual([true, true, true]);
  });

  it('offers Allow, Warn and Block on each row', () => {
    createWrapper();

    wrapper.findAllComponents(GlSegmentedControl).wrappers.forEach((control) => {
      expect(control.props('options').map(({ text }) => text)).toEqual(['Allow', 'Warn', 'Block']);
    });
  });

  it.each([
    ['a license rule', { rules: [{ type: 'license', denied: [] }] }, 'allow'],
    [
      'license_unknown set and no license rule',
      { rules: [], fallback_behavior: { license_unknown: 'block' } },
      'block',
    ],
  ])('shows the License unknown row with %s', (_, policy, action) => {
    createWrapper({ policy });

    expect(findRows()).toContainEqual(['License unknown', action]);
  });

  it('hides the License unknown row with neither a license rule nor license_unknown', () => {
    createWrapper({ policy: { rules: [{ type: 'malicious', denied: [{ is_malicious: true }] }] } });

    expect(findRows().map(([label]) => label)).not.toContain('License unknown');
  });

  describe.each([
    {
      name: 'a default policy',
      policy: {},
      action: 'warn',
      expected: ['update-property', { version_unknown: 'warn' }],
    },
    {
      name: 'a case set to a non-default value',
      policy: { fallback_behavior: { version_unknown: 'warn' } },
      action: 'allow',
      expected: ['remove-property'],
    },
    {
      name: 'a key the section does not show',
      policy: { fallback_behavior: { age_unknown: 'block' } },
      action: 'warn',
      expected: ['update-property', { age_unknown: 'block', version_unknown: 'warn' }],
    },
    {
      name: 'a key the section does not show and a changed case',
      policy: { fallback_behavior: { age_unknown: 'block', version_unknown: 'warn' } },
      action: 'allow',
      expected: ['update-property', { age_unknown: 'block' }],
    },
  ])('with $name', ({ policy, action, expected: [event, value] }) => {
    beforeEach(() => {
      createWrapper({ policy });
      findControl('version-unknown').vm.$emit('input', action);
    });

    it('emits only the changes that differ from the default', () => {
      expect(wrapper.emitted(event)).toEqual([['fallback_behavior', ...(value ? [value] : [])]]);
      expect(Object.keys(wrapper.emitted())).toEqual([event]);
    });
  });

  describe.each([
    ['an unknown action', { version_unknown: 'deny' }, 'deny'],
    ['a null action', { version_unknown: null }, 'null'],
  ])('with %s', (_, fallbackBehavior, selected) => {
    beforeEach(() => {
      createWrapper({ policy: { fallback_behavior: fallbackBehavior } });
    });

    it('shows the error and selects no option on that row', () => {
      expect(findError().exists()).toBe(true);
      expect(findControl('version-unknown').props('value')).toBe(selected);
    });

    it('rewrites the key once an option is picked', () => {
      findControl('version-unknown').vm.$emit('input', 'warn');

      expect(wrapper.emitted('update-property')).toEqual([
        ['fallback_behavior', { version_unknown: 'warn' }],
      ]);
    });

    it('removes the key on picking the default', () => {
      findControl('version-unknown').vm.$emit('input', 'allow');

      expect(wrapper.emitted('remove-property')).toEqual([['fallback_behavior']]);
    });
  });

  describe('with fallback_behavior that is not a map', () => {
    beforeEach(() => {
      createWrapper({ policy: { fallback_behavior: 'block' } });
    });

    it('shows the error and keeps every row on its default', () => {
      expect(findError().exists()).toBe(true);
      expect(findRows()).toEqual([
        ['Package not in the database', 'allow'],
        ['Version not in the database', 'allow'],
        ['Evaluation failed', 'block'],
      ]);
    });
  });

  describe('with a valid policy', () => {
    it('does not show the error', () => {
      createWrapper({ policy: { fallback_behavior: { version_unknown: 'warn' } } });

      expect(findError().exists()).toBe(false);
    });
  });

  describe('after the invalid value is replaced', () => {
    it('clears the error', async () => {
      createWrapper({ policy: { fallback_behavior: { version_unknown: 'deny' } } });
      await wrapper.setProps({ policy: { fallback_behavior: { version_unknown: 'warn' } } });

      expect(findError().exists()).toBe(false);
    });
  });

  describe('when the selected option is picked again', () => {
    it('emits nothing', () => {
      createWrapper({ policy: { fallback_behavior: { version_unknown: 'warn' } } });

      wrapper
        .findByTestId('fallback-behavior-version-unknown')
        .findComponent(GlSegmentedControl)
        .vm.$emit('input', 'warn');

      expect(wrapper.emitted()).toEqual({});
    });
  });

  describe('in a warn-only policy', () => {
    beforeEach(() => {
      createWrapper({ enforcementType: 'warn' });
    });

    it('explains that Block only records a warning', () => {
      expect(findWarnOnlyNote().text()).toBe('This policy only warns, so Block warns too.');
    });
  });

  describe('in an enforced policy', () => {
    beforeEach(() => {
      createWrapper({ enforcementType: 'enforced' });
    });

    it('does not show the warn-only note', () => {
      expect(findWarnOnlyNote().exists()).toBe(false);
    });
  });
});
