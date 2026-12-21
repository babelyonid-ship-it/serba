import { GlFormCheckbox, GlToggle } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import DuoCodeSuggestionsSettings from 'ee/ai/settings/components/duo_code_suggestions_settings.vue';
import CascadingLockIcon from '~/namespaces/cascading_settings/components/cascading_lock_icon.vue';
import DuoReadinessRow from '~/ai/settings/readiness/components/duo_readiness_row.vue';
import DuoReadinessSection from '~/ai/settings/readiness/components/duo_readiness_section.vue';

describe('DuoCodeSuggestionsSettings', () => {
  let wrapper;

  const unlocked = { lockedByAncestor: false, lockedByApplicationSetting: false };
  const lockedByAncestor = {
    lockedByAncestor: true,
    lockedByApplicationSetting: false,
    ancestorNamespace: { fullName: 'Parent group', path: '/parent' },
  };

  const createWrapper = ({ props = {}, provide = {} } = {}) => {
    wrapper = mountExtended(DuoCodeSuggestionsSettings, {
      propsData: {
        duoCodeSuggestionsAvailability: true,
        disabledCheckbox: false,
        ...props,
      },
      provide: {
        isGroupSettings: true,
        duoCodeSuggestionsCascadingSettings: unlocked,
        ...provide,
      },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
    });
  };

  const findCheckbox = () => wrapper.findComponent(GlFormCheckbox);
  const findInput = () => wrapper.find('input[type="checkbox"]');
  const findLockIcon = () => wrapper.findComponent(CascadingLockIcon);
  const findLabelTooltip = () =>
    getBinding(wrapper.findByTestId('duo-code-suggestions-label').element, 'gl-tooltip');

  it('renders the checkbox from the availability prop', () => {
    createWrapper();

    expect(findInput().element.checked).toBe(true);
    expect(findInput().element.disabled).toBe(false);
    expect(findLockIcon().exists()).toBe(false);
  });

  describe('when the checkbox is toggled', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('emits change', async () => {
      await findCheckbox().vm.$emit('input', false);

      expect(wrapper.emitted('change')).toEqual([[false]]);
    });
  });

  describe('when GitLab Duo is not available', () => {
    beforeEach(() => {
      createWrapper({ props: { disabledCheckbox: true } });
    });

    it('disables the checkbox', () => {
      expect(findInput().element.disabled).toBe(true);
    });
  });

  describe('label tooltip', () => {
    describe('when GitLab Duo is available', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('does not show a tooltip', () => {
        expect(findLabelTooltip().value).toBe('');
      });
    });

    describe('when GitLab Duo is not available', () => {
      beforeEach(() => {
        createWrapper({ props: { disabledCheckbox: true } });
      });

      it('explains why the checkbox is disabled', () => {
        expect(findLabelTooltip().value).toBe(
          'This setting only applies when GitLab Duo is available.',
        );
      });
    });
  });

  describe('when an ancestor locks the setting', () => {
    beforeEach(() => {
      createWrapper({ provide: { duoCodeSuggestionsCascadingSettings: lockedByAncestor } });
    });

    it('shows the lock icon and disables the checkbox', () => {
      expect(findLockIcon().exists()).toBe(true);
      expect(findInput().element.disabled).toBe(true);
    });
  });

  it('explains the group scope on group settings', () => {
    createWrapper();

    expect(wrapper.text()).toContain('for this group and its subgroups and projects');
  });

  it('explains the instance scope on admin settings', () => {
    createWrapper({ provide: { isGroupSettings: false } });

    expect(wrapper.text()).toContain('in the IDE for the instance');
  });

  describe('on group settings of GitLab Self-Managed', () => {
    beforeEach(() => {
      createWrapper({ provide: { isSaaS: false } });
    });

    it('says that only IDE extensions apply the setting', () => {
      expect(wrapper.text()).toContain('Only IDE extensions that check this setting apply it.');
    });
  });

  describe('on group settings of GitLab.com', () => {
    beforeEach(() => {
      createWrapper({ provide: { isSaaS: true } });
    });

    it('explains the group scope without the IDE extensions sentence', () => {
      expect(wrapper.text()).toContain('for this group and its subgroups and projects');
      expect(wrapper.text()).not.toContain('Only IDE extensions');
    });
  });

  describe('when sectioned', () => {
    const findSection = () => wrapper.findComponent(DuoReadinessSection);
    const findToggle = () => wrapper.findComponent(GlToggle);

    it('renders a readiness section with a heading and a toggle instead of the form group', () => {
      createWrapper({ props: { sectioned: true, sectionedHeadingTag: 'h4' } });

      expect(findSection().props()).toMatchObject({ title: 'Code Suggestions', headingTag: 'h4' });
      expect(wrapper.find('h4').text()).toBe('Code Suggestions');
      expect(findCheckbox().exists()).toBe(false);
      expect(findToggle().props('value')).toBe(true);
      expect(findToggle().props('disabled')).toBe(false);
    });

    describe.each`
      duoCodeSuggestionsAvailability | status
      ${true}                        | ${'done'}
      ${false}                       | ${'todo'}
    `(
      'when the setting is $duoCodeSuggestionsAvailability',
      ({ duoCodeSuggestionsAvailability, status }) => {
        beforeEach(() => {
          createWrapper({ props: { sectioned: true, duoCodeSuggestionsAvailability } });
        });

        it(`shows the ${status} status`, () => {
          expect(wrapper.findComponent(DuoReadinessRow).props('status')).toBe(status);
        });
      },
    );

    describe('when the toggle changes', () => {
      beforeEach(() => {
        createWrapper({ props: { sectioned: true } });
      });

      it('emits change', async () => {
        await findToggle().vm.$emit('change', false);

        expect(wrapper.emitted('change')).toEqual([[false]]);
      });
    });

    describe('when GitLab Duo is not available', () => {
      beforeEach(() => {
        createWrapper({ props: { sectioned: true, disabledCheckbox: true } });
      });

      it('disables the toggle and explains why', () => {
        expect(findToggle().props('disabled')).toBe(true);
        expect(wrapper.findComponent(DuoReadinessRow).props('disabled')).toBe(true);
        expect(wrapper.text()).toContain('This setting only applies when GitLab Duo is available.');
        expect(wrapper.text()).not.toContain('for this group and its subgroups and projects');
      });
    });

    describe('when an ancestor locks the setting', () => {
      beforeEach(() => {
        createWrapper({
          props: { sectioned: true },
          provide: { duoCodeSuggestionsCascadingSettings: lockedByAncestor },
        });
      });

      it('disables the toggle and shows the lock icon', () => {
        expect(findToggle().props('disabled')).toBe(true);
        expect(findLockIcon().exists()).toBe(true);
      });
    });
  });
});
