import { GlModal, GlCollapsibleListbox } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import BulkEnableProfileModal from 'ee/security_configuration/components/scan_profiles/bulk_enable_profile_modal.vue';
import { mockScanner } from './mock_data';

describe('BulkEnableProfileModal', () => {
  let wrapper;

  const customProfile = {
    ...mockScanner,
    id: 'gid://gitlab/Security::ScanProfile/3',
    name: 'Custom Secret Detection Profile',
    gitlabRecommended: false,
  };

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(BulkEnableProfileModal, {
      propsData: {
        visible: true,
        profiles: [customProfile, mockScanner],
        itemCount: 2,
        ...props,
      },
      stubs: { GlModal },
    });
  };

  const findModal = () => wrapper.findComponent(GlModal);
  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);

  it('lists every profile in the picker', () => {
    createComponent();

    expect(findListbox().props('items')).toEqual([
      { value: customProfile.id, text: customProfile.name },
      { value: mockScanner.id, text: mockScanner.name },
    ]);
  });

  it('preselects the default profile', () => {
    createComponent();

    expect(findListbox().props('selected')).toBe(mockScanner.id);
  });

  it('shows how many items the profile applies to', () => {
    createComponent({ itemCount: 2 });

    expect(findModal().text()).toContain('apply to 2 selected items');
  });

  it('emits confirm with the profile picked in the listbox', async () => {
    createComponent();

    findListbox().vm.$emit('select', customProfile.id);
    await findModal().vm.$emit('primary');

    expect(wrapper.emitted('confirm')).toEqual([[customProfile.id]]);
  });

  it('emits hidden after the modal is hidden', () => {
    createComponent();

    findModal().vm.$emit('hidden');

    expect(wrapper.emitted('hidden')).toHaveLength(1);
  });

  it('resets the selection to the default profile on reopening', async () => {
    createComponent({ visible: false });
    findListbox().vm.$emit('select', customProfile.id);

    await wrapper.setProps({ visible: true });

    expect(findListbox().props('selected')).toBe(mockScanner.id);
  });
});
