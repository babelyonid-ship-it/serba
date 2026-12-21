import { shallowMount } from '@vue/test-utils';
import { GlModal } from '@gitlab/ui';
import DeleteWikiModal from '~/wikis/components/delete_wiki_modal.vue';
import { mockLocation, restoreLocation } from '../test_utils';

describe('DeleteWikiModal', () => {
  let wrapper;
  let glModalDirective;

  const createComponent = (props = {}) => {
    glModalDirective = jest.fn();

    wrapper = shallowMount(DeleteWikiModal, {
      propsData: props,
      directives: {
        glModal: {
          bind(_, { value }) {
            glModalDirective(value);
          },
        },
      },
      provide: {
        wikiUrl: 'delete-wiki-url',
        pageHeading: 'Page title',
        csrfToken: 'csrf-token',
        pagePersisted: true,
      },
    });
  };

  const findDeleteModal = () => wrapper.findComponent(GlModal);
  const findBackUrlInput = () => wrapper.find('input[name="back_url"]');
  const submitModal = () => {
    jest.spyOn(wrapper.find('form').element, 'submit').mockImplementation(() => {});
    findDeleteModal().vm.$emit('ok');
  };

  it('does not send a back URL by default', () => {
    createComponent();
    submitModal();

    expect(findBackUrlInput().exists()).toBe(false);
    expect(wrapper.find('form').element.submit).toHaveBeenCalled();
  });

  describe('when returning to the current page', () => {
    beforeEach(() => {
      mockLocation('http://gitlab.com/gitlab-org/gitlab/-/wikis/pages?direction=desc');
      createComponent({ returnToCurrentPage: true });
      submitModal();
    });

    afterEach(() => {
      restoreLocation();
    });

    it('sends the current URL as the back URL', () => {
      expect(findBackUrlInput().element.value).toBe(
        'http://gitlab.com/gitlab-org/gitlab/-/wikis/pages?direction=desc',
      );
      expect(wrapper.find('form').element.submit).toHaveBeenCalled();
    });
  });

  it('renders a delete modal', () => {
    const modalId = 'delete-wiki-modal';

    createComponent();

    expect(findDeleteModal().props('modalId')).toBe(modalId);
    expect(glModalDirective).toHaveBeenCalledWith(modalId);
  });

  describe('when page is a template', () => {
    beforeEach(() => {
      mockLocation('http://gitlab.com/gitlab-org/gitlab/-/wikis/templates/abc');

      createComponent();
    });

    afterEach(() => {
      restoreLocation();
    });

    it('shows correct title and modal text', () => {
      expect(findDeleteModal().props('title')).toBe('Delete template "Page title"?');
      expect(findDeleteModal().text()).toContain('Are you sure you want to delete this template?');
    });
  });

  describe('when page is not a template', () => {
    beforeEach(() => {
      mockLocation('http://gitlab.com/gitlab-org/gitlab/-/wikis/abc');

      createComponent();
    });

    afterEach(() => {
      restoreLocation();
    });

    it('shows correct title and modal text', () => {
      expect(findDeleteModal().props('title')).toBe('Delete page "Page title"?');
      expect(findDeleteModal().text()).toContain('Are you sure you want to delete this page?');
    });
  });

  it('emits delete before submitting the delete form', () => {
    createComponent();
    const submit = jest.spyOn(wrapper.find('form').element, 'submit').mockImplementation(() => {});

    findDeleteModal().vm.$emit('ok');

    expect(wrapper.emitted('delete')).toHaveLength(1);
    expect(submit).toHaveBeenCalled();
  });
});
