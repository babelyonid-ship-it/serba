import { GlIcon, GlButton } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { file } from 'jest/ide/helpers';

import FileIcon from '~/vue_shared/components/file_icon.vue';
import FileRow from '~/vue_shared/components/file_row.vue';

const scrollIntoViewMock = jest.fn();
HTMLElement.prototype.scrollIntoView = scrollIntoViewMock;

describe('File row component', () => {
  let wrapper;

  function createComponent(propsData, router, slots) {
    wrapper = shallowMountExtended(FileRow, {
      propsData,
      router,
      slots,
      stubs: {
        GlTruncate: {
          template: '<div>{{ text }}</div>',
          props: ['text'],
        },
      },
    });
  }

  const findFileRowContainer = () => wrapper.findByTestId('file-row-container');
  const findFileButton = () => wrapper.findByTestId('file-row');

  it('renders name', () => {
    const fileName = 't4';
    createComponent({
      file: file(fileName),
      level: 0,
    });

    const name = wrapper.find('.file-row-name');

    expect(name.text().trim()).toEqual(fileName);
  });

  it('renders as button', () => {
    createComponent({
      file: file('t4'),
      level: 0,
    });
    expect(wrapper.find('button').exists()).toBe(true);
  });

  it.each`
    type      | active   | ariaCurrent
    ${'blob'} | ${true}  | ${'true'}
    ${'blob'} | ${false} | ${undefined}
    ${'tree'} | ${true}  | ${undefined}
  `(
    'sets aria-current to $ariaCurrent for an active: $active $type',
    ({ type, active, ariaCurrent }) => {
      createComponent({
        file: { ...file('t4'), type, active, opened: false, tree: [] },
        level: 0,
      });
      expect(findFileButton().attributes('aria-current')).toBe(ariaCurrent);
    },
  );

  it('renders the full path as title', () => {
    const filePath = 'path/to/file/with a very long folder name/';
    const fileName = 'foo.txt';

    createComponent({
      file: {
        name: fileName,
        isHeader: false,
        tree: [
          {
            parentPath: filePath,
          },
        ],
      },
      level: 1,
    });

    expect(findFileButton().attributes('title')).toBe('path/to/file/with a very long folder name/');
  });

  it('does not render a title attribute if no tree present', () => {
    createComponent({
      file: file('f1.txt'),
      level: 0,
    });

    expect(wrapper.element.title.trim()).toEqual('');
  });

  it('emits click-tree on tree click', () => {
    const fileName = 't3';
    createComponent({
      file: {
        ...file(fileName),
        type: 'tree',
      },
      level: 0,
    });

    findFileButton().trigger('click');

    expect(wrapper.emitted('click-tree')).toHaveLength(1);
  });

  it('emits click-row on tree click', () => {
    const fileName = 'folder';
    const filePath = 'path/to/folder';
    createComponent({ file: { ...file(fileName), type: 'tree', path: filePath }, level: 0 });

    findFileButton().trigger('click');

    expect(wrapper.emitted('click-row')).toHaveLength(1);
    expect(wrapper.emitted('click-tree')).toHaveLength(1);
  });

  it('emits click-file on blob click', () => {
    const fileName = 't3';
    const fileProp = {
      ...file(fileName),
      type: 'blob',
    };
    createComponent({
      file: fileProp,
      level: 1,
    });

    findFileButton().trigger('click');

    expect(wrapper.emitted('click-file')).toHaveLength(1);
  });

  it('emits click-row event on blob click', () => {
    const fileName = 'test.txt';
    createComponent({
      file: {
        ...file(fileName),
        type: 'blob',
      },
      level: 0,
    });

    findFileButton().trigger('click');

    expect(wrapper.emitted('click-row')).toHaveLength(1);
  });

  it('renders header for file', () => {
    createComponent({
      file: {
        isHeader: true,
        path: 'app/assets',
        tree: [],
      },
      level: 0,
    });

    expect(wrapper.attributes('title')).toBe('app/assets');
    expect(wrapper.text()).toBe('app/assets');
  });

  it('renders submodule icon', () => {
    const submodule = true;

    createComponent({
      file: {
        ...file(),
        submodule,
      },
      level: 0,
    });

    expect(wrapper.findComponent(FileIcon).props('submodule')).toBe(submodule);
  });

  it('renders link icon', () => {
    createComponent({
      file: {
        ...file(),
        linked: true,
      },
      level: 0,
    });

    expect(wrapper.findComponent(GlIcon).props('name')).toBe('link');
  });

  describe('accessible name', () => {
    it('does not set aria-label by default', () => {
      createComponent({ file: file('t4'), level: 0 });

      expect(findFileButton().attributes('aria-label')).toBeUndefined();
    });

    it('renders the default slot inside the file link', () => {
      createComponent({ file: file('t4'), level: 0 }, undefined, {
        default: '<span data-testid="default-slot">has a conflict</span>',
      });

      expect(findFileButton().find('[data-testid="default-slot"]').exists()).toBe(true);
    });
  });

  it('replaces the file icon with the icon slot', () => {
    createComponent({ file: file('t4'), level: 0 }, undefined, {
      icon: '<span data-testid="custom-icon"></span>',
    });

    expect(wrapper.findByTestId('custom-icon').exists()).toBe(true);
    expect(wrapper.findComponent(FileIcon).exists()).toBe(false);
  });

  describe('Show more button', () => {
    const findShowMoreButton = () => wrapper.findComponent(GlButton);

    describe('when file.isShowMore is true', () => {
      beforeEach(() => {
        createComponent({ file: { isShowMore: true, loading: false }, level: 0 });
      });

      it('renders show more button', () => {
        const showMoreButton = findShowMoreButton();

        expect(showMoreButton.props('category')).toBe('tertiary');
        expect(showMoreButton.props('loading')).toBe(false);
        expect(showMoreButton.text().trim()).toBe('Show more');
      });
    });

    describe('when show more button is clicked', () => {
      beforeEach(() => {
        createComponent({ file: { isShowMore: true, loading: false }, level: 0 });

        findShowMoreButton().vm.$emit('click');
      });

      it('emits show-more event', () => {
        expect(wrapper.emitted('show-more')).toHaveLength(1);
      });
    });

    it('shows loading state on show more button', () => {
      createComponent({ file: { isShowMore: true, loading: true }, level: 0 });

      expect(findShowMoreButton().props('loading')).toBe(true);
    });
  });

  describe('Skeleton loader', () => {
    describe('when file.isSkeleton is true', () => {
      beforeEach(() => {
        createComponent({ file: { isSkeleton: true, level: 0 }, level: 0 });
      });

      it('renders skeleton loader', () => {
        const container = findFileRowContainer();
        expect(container.exists()).toBe(true);
        expect(container.find('.gl-animate-skeleton-loader').exists()).toBe(true);
      });

      it('does not render file row content', () => {
        expect(findFileButton().exists()).toBe(false);
      });
    });

    describe('when showTreeToggle is true', () => {
      beforeEach(() => {
        createComponent({ file: { isSkeleton: true, level: 0 }, level: 0, showTreeToggle: true });
      });

      it('applies alignment class', () => {
        expect(findFileRowContainer().classes()).toContain('before:!gl-left-[calc(0.75rem-0.5px)]');
      });
    });

    describe('when showTreeToggle is false', () => {
      beforeEach(() => {
        createComponent({ file: { isSkeleton: true, level: 0 }, level: 0, showTreeToggle: false });
      });

      it('does not apply alignment class', () => {
        expect(findFileRowContainer().classes()).not.toContain(
          'before:!gl-left-[calc(0.75rem-0.5px)]',
        );
      });
    });

    it('sets --level style to file.level', () => {
      createComponent({ file: { isSkeleton: true, level: 2 }, level: 0, showTreeToggle: true });

      expect(findFileRowContainer().attributes('style')).toContain('--level: 2');
    });
  });

  describe('rovingTabindex prop', () => {
    it('sets tabindex to 0 by default', () => {
      createComponent({
        file: file('test.txt'),
        level: 0,
        rovingTabindex: false,
      });

      expect(findFileButton().attributes('tabindex')).toBe('0');
    });

    describe('when rovingTabindex is true', () => {
      beforeEach(() => {
        createComponent({
          file: file('test.txt'),
          level: 0,
          rovingTabindex: true,
        });
      });

      it('sets tabindex to -1', () => {
        expect(findFileButton().attributes('tabindex')).toBe('-1');
      });
    });
  });

  it('emits click-submodule for submodules', () => {
    createComponent({
      file: { ...file('sub'), submodule: true, webUrl: 'https://ext.com' },
      level: 0,
    });

    findFileButton().trigger('click');

    expect(wrapper.emitted('click-submodule')).toHaveLength(1);
  });

  describe('Tree toggle chevron button', () => {
    const findChevronButton = () => wrapper.findComponentByTestId('tree-toggle-button');
    const folderPath = 'path/to/folder';
    const mockFile = { ...file(folderPath), type: 'tree', opened: false };

    beforeEach(() => {
      createComponent({
        file: mockFile,
        level: 0,
        showTreeToggle: true,
      });
    });

    it('renders chevron button with correct icon and text text', () => {
      expect(findChevronButton().props()).toMatchObject({
        category: 'tertiary',
        size: 'small',
        icon: 'chevron-right',
      });

      expect(findChevronButton().attributes('aria-label')).toBe('Expand path/to/folder directory');

      // Ensure correct icon and aria-label when folder is expanded
      createComponent({ file: { ...mockFile, opened: true }, level: 0, showTreeToggle: true });
      expect(findChevronButton().props('icon')).toBe('chevron-down');
      expect(findChevronButton().attributes('aria-label')).toBe(
        'Collapse path/to/folder directory',
      );
    });

    it('aligns the chevron icon correctly with indentation line', () => {
      expect(findFileRowContainer().classes()).toContain('before:!gl-left-[calc(0.75rem-0.5px)]');
    });

    describe('when showTreeToggle is false', () => {
      beforeEach(() => {
        createComponent({ file: mockFile, level: 0, showTreeToggle: false });
      });

      it('does not apply alignment class', () => {
        expect(findFileRowContainer().classes()).not.toContain(
          'before:!gl-left-[calc(0.75rem-0.5px)]',
        );
      });
    });

    describe('when clicked', () => {
      beforeEach(() => {
        findChevronButton().vm.$emit('click', { stopPropagation: jest.fn() });
      });

      it('emits toggle-tree', () => {
        expect(wrapper.emitted('toggle-tree')).toHaveLength(1);
      });
    });

    it('does not render the chevron button with showTreeToggle set to false', () => {
      createComponent({
        file: mockFile,
        level: 0,
        showTreeToggle: false,
      });

      expect(findChevronButton().exists()).toBe(false);
    });
  });

  describe('when file does not have href', () => {
    beforeEach(() => {
      createComponent({
        file: file('test.rb'),
        level: 0,
      });
    });

    it('renders as button element', () => {
      expect(findFileButton().element.tagName).toBe('BUTTON');
      expect(findFileButton().attributes('href')).toBeUndefined();
    });
  });

  describe('when file has href', () => {
    beforeEach(() => {
      createComponent({
        file: {
          name: 'Readme.md',
          href: '/gitlab-org/gitlab/-/tree/readme.md',
        },
        level: 0,
      });
    });

    it('renders as link', () => {
      expect(findFileButton().element.tagName).toBe('A');
      expect(findFileButton().attributes('href')).toBe('/gitlab-org/gitlab/-/tree/readme.md');
    });
  });

  describe('when a file with href is clicked', () => {
    let preventDefaultSpy;

    beforeEach(() => {
      createComponent({
        file: {
          name: 'Readme.md',
          href: '/gitlab-org/gitlab/-/tree/readme.md',
        },
        level: 0,
      });

      const event = new MouseEvent('click', { bubbles: true, cancelable: true });
      preventDefaultSpy = jest.spyOn(event, 'preventDefault');

      findFileButton().element.dispatchEvent(event);
    });

    it('prevents default', () => {
      expect(preventDefaultSpy).toHaveBeenCalled();
    });
  });

  describe('when clicking blob', () => {
    beforeEach(() => {
      createComponent({
        file: {
          ...file('test.rb'),
          type: 'blob',
        },
        level: 0,
      });

      findFileButton().trigger('click');
    });

    it('emits click-row and click-file', () => {
      expect(wrapper.emitted('click-row')).toHaveLength(1);
      expect(wrapper.emitted('click-file')).toHaveLength(1);
    });
  });
});
