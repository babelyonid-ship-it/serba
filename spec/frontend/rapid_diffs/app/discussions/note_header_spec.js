import { shallowMount } from '@vue/test-utils';
import { GlAvatar, GlAvatarLink, GlBadge, GlLoadingIcon } from '@gitlab/ui';
import NoteHeader from '~/rapid_diffs/app/discussions/note_header.vue';
import ImportedBadge from '~/vue_shared/components/imported_badge.vue';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import NoteAuthor from '~/rapid_diffs/app/discussions/note_author.vue';

describe('NoteHeader', () => {
  let wrapper;

  const createComponent = (props = {}, slots = {}) => {
    wrapper = shallowMount(NoteHeader, {
      propsData: props,
      slots,
    });
  };

  const findAuthorLink = () => wrapper.find('a[data-username]');
  const findAvatarLink = () => wrapper.findComponent(GlAvatarLink);
  const findTimeAgoTooltip = () => wrapper.findComponent(TimeAgoTooltip);
  const findImportedBadge = () => wrapper.findComponent(ImportedBadge);
  const findInternalNoteBadge = () => wrapper.findComponent(GlBadge);
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);

  describe('author', () => {
    it('shows avatar with link', () => {
      const author = {
        id: 'gid://gitlab/User/123',
        name: 'John Doe',
        username: 'johndoe',
        path: '/johndoe',
        avatar_url: '/avatar',
      };
      createComponent({ author });
      expect(wrapper.findComponent(GlAvatarLink).attributes()).toMatchObject({
        href: author.path,
        'data-user-id': '123',
        'data-username': author.username,
      });
      expect(wrapper.findComponent(GlAvatar).props()).toMatchObject({
        src: author.avatar_url,
        entityName: author.username,
        alt: author.name,
        size: 24,
      });
    });

    it('shows author', () => {
      const author = {
        id: 'gid://gitlab/User/123',
        name: 'John Doe',
        username: 'johndoe',
        path: '/johndoe',
      };
      createComponent({ author });
      expect(wrapper.findComponent(NoteAuthor).props('author')).toStrictEqual(author);
    });

    describe('when no author is provided', () => {
      beforeEach(() => {
        createComponent({ author: null });
      });

      it('shows deleted user message instead of user link', () => {
        expect(findAuthorLink().exists()).toBe(false);
        expect(wrapper.text()).toContain('A deleted user');
      });
    });
  });

  describe('showAvatar prop', () => {
    const author = {
      id: 'gid://gitlab/User/123',
      name: 'John Doe',
      username: 'johndoe',
      path: '/johndoe',
      avatar_url: '/avatar',
    };

    describe('when showAvatar is true', () => {
      beforeEach(() => {
        createComponent({ author, showAvatar: true });
      });

      it('shows avatar', () => {
        expect(findAvatarLink().exists()).toBe(true);
      });
    });

    it('shows avatar by default', () => {
      createComponent({ author });
      expect(findAvatarLink().exists()).toBe(true);
    });

    describe('when showAvatar is false', () => {
      beforeEach(() => {
        createComponent({ author, showAvatar: false });
      });

      it('does not show avatar', () => {
        expect(findAvatarLink().exists()).toBe(false);
      });
    });
  });

  describe('timestamp', () => {
    describe('when createdAt is null', () => {
      beforeEach(() => {
        createComponent({ createdAt: null });
      });

      it('does not show timestamp', () => {
        expect(findTimeAgoTooltip().exists()).toBe(false);
      });
    });

    describe('when noteId is not provided', () => {
      let tooltip;

      beforeEach(() => {
        createComponent({ createdAt: '2024-01-01T10:00:00Z' });
        tooltip = findTimeAgoTooltip();
      });

      it('shows timestamp without link', () => {
        expect(tooltip.exists()).toBe(true);
        expect(tooltip.props('time')).toBe('2024-01-01T10:00:00Z');
        expect(tooltip.props('tooltipPlacement')).toBe('bottom');
        expect(tooltip.props('href')).toBe('');
      });
    });

    describe('when noteId is provided', () => {
      let tooltip;

      beforeEach(() => {
        createComponent({ createdAt: '2024-01-01T10:00:00Z', noteId: '456' });
        tooltip = findTimeAgoTooltip();
      });

      it('shows timestamp with link', () => {
        expect(tooltip.exists()).toBe(true);
        expect(tooltip.attributes('href')).toBe('#note_456');
      });
    });

    it('converts GraphQL ID to numeric ID for link', () => {
      createComponent({ createdAt: '2024-01-01T10:00:00Z', noteId: 'gid://gitlab/Note/789' });
      expect(findTimeAgoTooltip().attributes('href')).toBe('#note_789');
    });

    describe('when noteUrl is provided', () => {
      beforeEach(() => {
        createComponent({
          createdAt: '2024-01-01T10:00:00Z',
          noteId: '456',
          noteUrl: '/custom/url',
        });
      });

      it('uses noteUrl', () => {
        expect(findTimeAgoTooltip().attributes('href')).toBe('/custom/url');
      });
    });

    describe('with filePaths injected', () => {
      const createComponentWithFilePaths = (props = {}, filePaths = {}) => {
        wrapper = shallowMount(NoteHeader, {
          propsData: props,
          provide: { filePaths },
        });
      };

      describe('when old and new path are the same', () => {
        let href;

        beforeEach(() => {
          createComponentWithFilePaths(
            { createdAt: '2024-01-01T10:00:00Z', noteId: '456' },
            { oldPath: 'foo/bar.rb', newPath: 'foo/bar.rb' },
          );
          href = findTimeAgoTooltip().attributes('href');
        });

        it('builds timestamp link with file_path param', () => {
          expect(href).toContain('file_path=foo%2Fbar.rb');
          expect(href).toContain('#note_456');
        });
      });

      describe('when paths differ', () => {
        let href;

        beforeEach(() => {
          createComponentWithFilePaths(
            { createdAt: '2024-01-01T10:00:00Z', noteId: '456' },
            { oldPath: 'old/file.rb', newPath: 'new/file.rb' },
          );
          href = findTimeAgoTooltip().attributes('href');
        });

        it('builds timestamp link with old_path and new_path params', () => {
          expect(href).toContain('old_path=old%2Ffile.rb');
          expect(href).toContain('new_path=new%2Ffile.rb');
          expect(href).toContain('#note_456');
        });
      });

      it('still prefers noteUrl over filePaths', () => {
        createComponentWithFilePaths(
          { createdAt: '2024-01-01T10:00:00Z', noteId: '456', noteUrl: '/custom/url' },
          { oldPath: 'foo/bar.rb', newPath: 'foo/bar.rb' },
        );
        expect(findTimeAgoTooltip().attributes('href')).toBe('/custom/url');
      });
    });
  });

  describe('imported badge', () => {
    describe('when isImported is false', () => {
      beforeEach(() => {
        createComponent({ isImported: false });
      });

      it('does not show', () => {
        expect(findImportedBadge().exists()).toBe(false);
      });
    });

    describe('when isImported is true', () => {
      beforeEach(() => {
        createComponent({ isImported: true });
      });

      it('shows', () => {
        expect(findImportedBadge().exists()).toBe(true);
      });
    });
  });

  describe('badge slot', () => {
    it('renders content passed to badge slot', () => {
      wrapper = shallowMount(NoteHeader, {
        propsData: {},
        slots: { badge: '<span data-testid="custom-badge">Custom</span>' },
      });
      expect(wrapper.find('[data-testid="custom-badge"]').text()).toBe('Custom');
    });
  });

  describe('default slot', () => {
    beforeEach(() => {
      createComponent({}, { default: '<span data-testid="custom-content">Custom</span>' });
    });

    it('renders content passed to the default slot', () => {
      expect(wrapper.find('[data-testid="custom-content"]').text()).toBe('Custom');
    });
  });

  describe('author display options', () => {
    const author = {
      id: 'gid://gitlab/User/123',
      name: 'John Doe',
      username: 'johndoe',
      path: '/johndoe',
    };

    describe('by default', () => {
      beforeEach(() => createComponent({ author }));

      it('shows the username and lets the author name wrap', () => {
        expect(wrapper.findComponent(NoteAuthor).props()).toMatchObject({
          showUsername: true,
          truncate: false,
        });
      });
    });

    describe('when hideUsername is true', () => {
      beforeEach(() => createComponent({ author, hideUsername: true }));

      it('hides the username', () => {
        expect(wrapper.findComponent(NoteAuthor).props('showUsername')).toBe(false);
      });
    });

    describe('when singleLine is true', () => {
      beforeEach(() => createComponent({ author, singleLine: true }));

      it('truncates the author name', () => {
        expect(wrapper.findComponent(NoteAuthor).props('truncate')).toBe(true);
      });
    });
  });

  describe('internal note badge', () => {
    describe('when isInternalNote is false', () => {
      beforeEach(() => {
        createComponent({ isInternalNote: false });
      });

      it('does not show', () => {
        expect(findInternalNoteBadge().exists()).toBe(false);
      });
    });

    describe('when isInternalNote is true', () => {
      let badge;

      beforeEach(() => {
        createComponent({ isInternalNote: true });
        badge = findInternalNoteBadge();
      });

      it('shows', () => {
        expect(badge.props('variant')).toBe('warning');
        expect(badge.text()).toBe('Internal note');
        expect(badge.attributes('title')).toBe(
          'This internal note will always remain confidential',
        );
      });
    });
  });

  describe('loading icon', () => {
    describe('when isUpdating is false', () => {
      beforeEach(() => {
        createComponent({ isUpdating: false });
      });

      it('does not show', () => {
        expect(findLoadingIcon().exists()).toBe(false);
      });
    });

    describe('when isUpdating is true', () => {
      let loadingIcon;

      beforeEach(() => {
        createComponent({ isUpdating: true });
        loadingIcon = findLoadingIcon();
      });

      it('shows', () => {
        expect(loadingIcon.exists()).toBe(true);
        expect(loadingIcon.props('size')).toBe('sm');
        expect(loadingIcon.props('label')).toBe('Comment is being updated');
      });
    });
  });
});
