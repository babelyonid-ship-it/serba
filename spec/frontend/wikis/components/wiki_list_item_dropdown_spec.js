import { GlDisclosureDropdown, GlDisclosureDropdownItem, GlModal } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import { stubComponent } from 'helpers/stub_component';
import WikiListItemDropdown from '~/wikis/components/wiki_list_item_dropdown.vue';
import DeleteWikiModal from '~/wikis/components/delete_wiki_modal.vue';

describe('WikiListItemDropdown', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = mountExtended(WikiListItemDropdown, {
      propsData: {
        pageHeading: 'Getting started',
        wikiUrl: '/group/project/-/wikis/getting-started',
        historyUrl: '/group/project/-/wikis/getting-started/history',
        canDelete: true,
        ...props,
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      stubs: {
        GlModal: stubComponent(GlModal, { template: '<div><slot></slot></div>' }),
      },
    });
  };

  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findHistoryItem = () => wrapper.findAllComponents(GlDisclosureDropdownItem).at(0);
  const findDeleteModal = () => wrapper.findComponent(DeleteWikiModal);

  it('names the toggle after the page', () => {
    createComponent();

    expect(findDropdown().props()).toMatchObject({
      toggleText: 'More actions for Getting started',
      textSrOnly: true,
      icon: 'ellipsis_v',
      size: 'small',
    });
  });

  it('does not escape the page title in the toggle text', () => {
    createComponent({ pageHeading: "What's new" });

    expect(findDropdown().props('toggleText')).toBe("More actions for What's new");
  });

  it('shows a tooltip only while the dropdown is closed', async () => {
    createComponent();
    const tooltip = () => getBinding(findDropdown().element, 'gl-tooltip').value;

    expect(tooltip()).toBe('More actions');

    await findDropdown().vm.$emit('shown');

    expect(tooltip()).toBe('');
  });

  it('emits shown and hidden as the dropdown opens and closes', async () => {
    createComponent();

    await findDropdown().vm.$emit('shown');
    await findDropdown().vm.$emit('hidden');

    expect(wrapper.emitted('shown')).toHaveLength(1);
    expect(wrapper.emitted('hidden')).toHaveLength(1);
  });

  it('links to the page history', () => {
    createComponent();

    expect(findHistoryItem().props('item')).toMatchObject({
      text: 'Page history',
      href: '/group/project/-/wikis/getting-started/history',
    });
  });

  describe('when the user can delete the page', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the delete modal as a dropdown item with a unique modal id', () => {
      expect(findDeleteModal().props('showAsDropdownItem')).toBe(true);
      expect(findDeleteModal().props('modalId')).toMatch(/^delete-wiki-modal-\d+$/);
      expect(findDeleteModal().props('returnToCurrentPage')).toBe(true);
    });

    it('deletes this page from the modal', () => {
      expect(findDeleteModal().find('form').attributes('action')).toBe(
        '/group/project/-/wikis/getting-started',
      );
      expect(findDeleteModal().findComponent(GlModal).props('title')).toBe(
        'Delete page "Getting started"?',
      );
    });
  });

  describe('when the user cannot delete the page', () => {
    beforeEach(() => {
      createComponent({ canDelete: false });
    });

    it('does not render the delete modal', () => {
      expect(findDeleteModal().exists()).toBe(false);
    });
  });
});
