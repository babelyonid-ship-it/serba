import { nextTick } from 'vue';
import { GlSkeletonLoader, GlButton } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { isLoggedIn } from '~/lib/utils/common_utils';
import DesignToolbar from '~/work_items/components/design_management/design_preview/design_toolbar.vue';
import CloseButton from '~/work_items/components/design_management/design_preview/close_button.vue';
import ArchiveDesignButton from '~/work_items/components/design_management/archive_design_button.vue';
import ImportedBadge from '~/vue_shared/components/imported_badge.vue';
import TodosToggle from '~/work_items/components/shared/todos_toggle.vue';
import mockDesign from './mock_design';

jest.mock('~/lib/utils/common_utils');

describe('DesignToolbar', () => {
  let wrapper;

  function createComponent({
    isLoading = false,
    design = mockDesign,
    isLatestVersion = true,
    canUpdateDesign = true,
    isTodoUpdating = false,
  } = {}) {
    wrapper = shallowMountExtended(DesignToolbar, {
      propsData: {
        isLoading,
        design,
        isSidebarOpen: true,
        designFilename: design.filename,
        isLatestVersion,
        canUpdateDesign,
        isTodoUpdating,
      },
      isLoggedIn: isLoggedIn(),
    });
  }

  beforeEach(() => {
    isLoggedIn.mockReturnValue(true);
  });

  const findWorkItemTodos = () => wrapper.findComponent(TodosToggle);
  const findImportedBadge = () => wrapper.findComponent(ImportedBadge);
  const findGlSkeletonLoader = () => wrapper.findComponent(GlSkeletonLoader);
  const findDesignTitle = () => wrapper.find('h2').text();

  describe('when loading', () => {
    beforeEach(() => {
      createComponent({ isLoading: true });
    });

    it('renders skeleton loader', () => {
      expect(findGlSkeletonLoader().exists()).toBe(true);
    });
  });

  describe('when loaded', () => {
    beforeEach(() => {
      createComponent();
    });

    it('does not render skeleton loader', () => {
      expect(findGlSkeletonLoader().exists()).toBe(false);
    });
  });

  it('renders issue title and design filename', () => {
    createComponent();

    expect(findDesignTitle()).toContain('My precious issue');
    expect(findDesignTitle()).toContain(mockDesign.filename);
  });

  it('renders download button with correct link', () => {
    createComponent();

    expect(wrapper.findComponent(GlButton).attributes('href')).toBe(mockDesign.image);
  });

  it('renders close button', () => {
    createComponent();

    expect(wrapper.findComponent(CloseButton).exists()).toBe(true);
  });

  it.each`
    canUpdateDesign | shouldRender
    ${true}         | ${true}
    ${false}        | ${false}
  `(
    'renders archive design button based on canUpdateDesign=$canUpdateDesign',
    ({ canUpdateDesign, shouldRender }) => {
      createComponent({ canUpdateDesign });

      expect(wrapper.findComponent(ArchiveDesignButton).exists()).toBe(shouldRender);
    },
  );

  describe('when design is imported', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders imported badge', () => {
      expect(findImportedBadge().exists()).toBe(true);
    });
  });

  describe('when design is not imported', () => {
    beforeEach(() => {
      createComponent({ design: { ...mockDesign, imported: false } });
    });

    it('does not render imported badge', () => {
      expect(findImportedBadge().exists()).toBe(false);
    });
  });

  describe('when clicking on toggle sidebar button', () => {
    beforeEach(async () => {
      createComponent();

      wrapper.findComponentByTestId('toggle-design-sidebar').vm.$emit('click');
      await nextTick();
    });

    it('emits toggle-sidebar event', () => {
      expect(wrapper.emitted('toggle-sidebar')).toHaveLength(1);
    });
  });

  it('renders todos widget if logged in', () => {
    createComponent();

    expect(findWorkItemTodos().props('currentUserTodos')).toEqual([]);
    expect(findWorkItemTodos().props('isUpdating')).toBe(false);
    expect(findWorkItemTodos().props('size')).toBe('medium');
  });

  it('passes isTodoUpdating down to the toggle', () => {
    createComponent({ isTodoUpdating: true });

    expect(findWorkItemTodos().props('isUpdating')).toBe(true);
  });

  describe('when the todo button is toggled', () => {
    beforeEach(() => {
      createComponent();

      findWorkItemTodos().vm.$emit('toggle');
    });

    it('emits `toggle-todo`', () => {
      expect(wrapper.emitted('toggle-todo')).toEqual([[]]);
    });
  });

  describe('when user is not logged in', () => {
    beforeEach(() => {
      isLoggedIn.mockReturnValue(false);
      createComponent();
    });

    it('does not renders todos component', () => {
      expect(findWorkItemTodos().exists()).toBe(false);
    });
  });
});
