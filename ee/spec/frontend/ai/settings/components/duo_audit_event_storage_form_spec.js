import { shallowMount } from '@vue/test-utils';
import { GlFormCheckbox, GlFormGroup } from '@gitlab/ui';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import CascadingLockIcon from '~/namespaces/cascading_settings/components/cascading_lock_icon.vue';
import DuoAuditEventStorageForm from 'ee/ai/settings/components/duo_audit_event_storage_form.vue';

describe('DuoAuditEventStorageForm', () => {
  let wrapper;

  const createComponent = ({
    props = {},
    injectedProps = {},
    mockTooltipDirective = true,
  } = {}) => {
    wrapper = extendedWrapper(
      shallowMount(DuoAuditEventStorageForm, {
        provide: {
          aiAuditEventsStorageEnabled: false,
          aiAuditEventsStorageCascadingSettings: null,
          ...injectedProps,
        },
        propsData: {
          ...props,
        },
        stubs: {
          GlFormCheckbox,
          GlFormGroup,
        },
        // Under Vue 3, the mock tooltip directive prevents `setProps` from updating props.
        directives: mockTooltipDirective ? { GlTooltip: createMockDirective('gl-tooltip') } : null,
      }),
    );
  };

  const findTitle = () => wrapper.findComponent(GlFormGroup);
  const findCheckbox = () => wrapper.findComponent(GlFormCheckbox);
  const findCascadingLockIcon = () => wrapper.findComponent(CascadingLockIcon);

  beforeEach(() => {
    createComponent();
  });

  it('has the correct title', () => {
    expect(findTitle().props('label')).toBe('AI audit event storage');
  });

  it('has the correct label', () => {
    expect(findCheckbox().text()).toContain('Store AI audit events');
  });

  it('has the correct help text', () => {
    expect(findCheckbox().text()).toContain(
      'When you turn on this setting, GitLab stores new AI audit events to the database or ClickHouse and to the audit log file (audit_json.log). Real-time streaming of AI audit events is not affected.',
    );
  });

  it('renders the checkbox unchecked by default', () => {
    expect(findCheckbox().props('checked')).toBe(false);
  });

  describe.each`
    aiAuditEventsStorageEnabled | description
    ${true}                     | ${'checked'}
    ${false}                    | ${'unchecked'}
  `(
    'when aiAuditEventsStorageEnabled is set to $aiAuditEventsStorageEnabled',
    ({ aiAuditEventsStorageEnabled, description }) => {
      beforeEach(() => {
        createComponent({ injectedProps: { aiAuditEventsStorageEnabled } });
      });

      it(`renders the checkbox as ${description}`, () => {
        expect(findCheckbox().props('checked')).toBe(aiAuditEventsStorageEnabled);
      });
    },
  );

  describe('checked prop', () => {
    describe('when the checked prop is not passed', () => {
      beforeEach(() => {
        createComponent({ injectedProps: { aiAuditEventsStorageEnabled: true } });
      });

      it('keeps the injected value', () => {
        expect(findCheckbox().props('checked')).toBe(true);
      });
    });

    describe('when the checked prop changes', () => {
      beforeEach(() => {
        createComponent({
          props: { checked: true },
          injectedProps: { aiAuditEventsStorageEnabled: true },
          mockTooltipDirective: false,
        });
      });

      it('updates the checkbox', async () => {
        await wrapper.setProps({ checked: false });

        expect(findCheckbox().props('checked')).toBe(false);
      });
    });
  });

  describe('when the checkbox is toggled', () => {
    it('emits change event with the new value', () => {
      findCheckbox().vm.$emit('input', true);
      findCheckbox().vm.$emit('change', true);

      expect(wrapper.emitted('change')).toEqual([[true]]);
    });
  });

  describe('when disabledCheckbox prop is true', () => {
    beforeEach(() => {
      createComponent({ props: { disabledCheckbox: true } });
    });

    it('disables the checkbox', () => {
      expect(findCheckbox().props('disabled')).toBe(true);
    });
  });

  describe('when disabledCheckbox prop is false', () => {
    beforeEach(() => {
      createComponent({ props: { disabledCheckbox: false } });
    });

    it('does not disable the checkbox', () => {
      expect(findCheckbox().props('disabled')).toBe(false);
    });
  });

  describe('disabled tooltip', () => {
    const findTooltip = () =>
      getBinding(wrapper.findByTestId('ai-audit-events-storage-label').element, 'gl-tooltip');

    describe('when the checkbox is disabled', () => {
      beforeEach(() => {
        createComponent({ props: { disabledCheckbox: true } });
      });

      it('shows the default tooltip', () => {
        expect(findTooltip().value).toBe('This setting only applies when GitLab Duo is available.');
      });
    });

    describe('when disabledTooltip is provided', () => {
      beforeEach(() => {
        createComponent({
          props: { disabledCheckbox: true, disabledTooltip: 'Turn on AI Governance first.' },
        });
      });

      it('shows the disabledTooltip prop', () => {
        expect(findTooltip().value).toBe('Turn on AI Governance first.');
      });
    });

    describe('when the checkbox is enabled', () => {
      beforeEach(() => {
        createComponent({ props: { disabledTooltip: 'Turn on AI Governance first.' } });
      });

      it('does not show a tooltip', () => {
        expect(findTooltip().value).toBe('');
      });
    });
  });

  describe('cascading lock icon', () => {
    describe('when cascading settings are null', () => {
      beforeEach(() => {
        createComponent({ injectedProps: { aiAuditEventsStorageCascadingSettings: null } });
      });

      it('does not render', () => {
        expect(findCascadingLockIcon().exists()).toBe(false);
      });
    });

    describe('when cascading settings are empty', () => {
      beforeEach(() => {
        createComponent({ injectedProps: { aiAuditEventsStorageCascadingSettings: {} } });
      });

      it('does not render', () => {
        expect(findCascadingLockIcon().exists()).toBe(false);
      });
    });

    describe('when cascading settings are present', () => {
      beforeEach(() => {
        createComponent({
          injectedProps: {
            aiAuditEventsStorageCascadingSettings: {
              lockedByAncestor: false,
              lockedByApplicationSetting: false,
              ancestorNamespace: null,
            },
          },
        });
      });

      it('renders', () => {
        expect(findCascadingLockIcon().exists()).toBe(true);
        expect(findCascadingLockIcon().props()).toMatchObject({
          isLockedByGroupAncestor: false,
          isLockedByApplicationSettings: false,
          ancestorNamespace: null,
        });
      });
    });

    describe.each`
      lockedByAncestor | lockedByApplicationSetting
      ${true}          | ${false}
      ${false}         | ${true}
    `(
      'when locked (lockedByAncestor: $lockedByAncestor, lockedByApplicationSetting: $lockedByApplicationSetting)',
      ({ lockedByAncestor, lockedByApplicationSetting }) => {
        beforeEach(() => {
          createComponent({
            injectedProps: {
              aiAuditEventsStorageCascadingSettings: {
                lockedByAncestor,
                lockedByApplicationSetting,
              },
            },
          });
        });

        it('disables the checkbox', () => {
          expect(findCheckbox().props('disabled')).toBe(true);
        });
      },
    );

    describe('when not locked', () => {
      beforeEach(() => {
        createComponent({
          injectedProps: {
            aiAuditEventsStorageCascadingSettings: {
              lockedByAncestor: false,
              lockedByApplicationSetting: false,
            },
          },
        });
      });

      it('does not disable the checkbox', () => {
        expect(findCheckbox().props('disabled')).toBe(false);
      });
    });
  });
});
