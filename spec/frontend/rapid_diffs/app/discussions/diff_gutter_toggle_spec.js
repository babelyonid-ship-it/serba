import { shallowMount } from '@vue/test-utils';
import { GlIcon, GlAvatar } from '@gitlab/ui';
import DiffGutterToggle from '~/rapid_diffs/app/discussions/diff_gutter_toggle.vue';

describe('DiffGutterToggle', () => {
  let wrapper;

  const findCollapseToggle = () => wrapper.find('[data-testid="collapse-toggle"]');
  const findGutterAvatars = () => wrapper.findAll('[data-testid="gutter-avatar"]');
  const findMoreCount = () => wrapper.find('[data-testid="more-count"]');

  const createDiscussion = (overrides = {}) => ({
    id: '1',
    hidden: false,
    notes: [
      {
        id: 'note-1',
        note: 'A comment',
        author: { name: 'Author', avatar_url: 'avatar.png', id: 1 },
      },
    ],
    ...overrides,
  });

  const createComponent = (discussions = [], expanded = true) => {
    wrapper = shallowMount(DiffGutterToggle, {
      propsData: { discussions, expanded },
      attachTo: document.body,
    });
  };

  describe('when there are no discussions', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders nothing', () => {
      expect(wrapper.find('[data-gutter-toggle]').exists()).toBe(false);
    });
  });

  describe('when discussions are expanded', () => {
    beforeEach(() => {
      createComponent([createDiscussion()]);
    });

    it('renders collapse button', () => {
      expect(findCollapseToggle().exists()).toBe(true);
      expect(wrapper.findComponent(GlIcon).props('name')).toBe('collapse');
    });
  });

  describe('when discussions are collapsed', () => {
    beforeEach(() => {
      createComponent([createDiscussion()], false);
    });

    it('renders avatars', () => {
      expect(findCollapseToggle().exists()).toBe(false);
      expect(wrapper.findAllComponents(GlAvatar)).toHaveLength(1);
    });
  });

  describe('when there are many notes', () => {
    beforeEach(() => {
      const notes = Array.from({ length: 5 }, (_, i) => ({
        id: `note-${i}`,
        note: `Comment ${i}`,
        author: { name: `Author ${i}`, avatar_url: `avatar${i}.png`, id: i },
      }));
      createComponent([createDiscussion({ notes })], false);
    });

    it('renders more count', () => {
      expect(findGutterAvatars()).toHaveLength(3);
      expect(findMoreCount().text()).toBe('+2');
    });
  });

  describe('when collapse button is clicked', () => {
    beforeEach(() => {
      createComponent([createDiscussion()]);
      findCollapseToggle().trigger('click');
    });

    it('emits toggle with true', () => {
      expect(wrapper.emitted('toggle')).toStrictEqual([[true]]);
    });
  });

  describe('when avatar is clicked', () => {
    beforeEach(() => {
      createComponent([createDiscussion()], false);
      wrapper.find('button').trigger('click');
    });

    it('emits toggle with false', () => {
      expect(wrapper.emitted('toggle')).toStrictEqual([[false]]);
    });
  });

  it('retains focus on button after collapsing', async () => {
    createComponent([createDiscussion()]);
    findCollapseToggle().element.focus();
    await findCollapseToggle().trigger('click');
    expect(document.activeElement).toBe(wrapper.find('button').element);
  });

  it('retains focus on button after expanding', async () => {
    createComponent([createDiscussion()], false);
    wrapper.find('button').element.focus();
    await wrapper.find('button').trigger('click');
    expect(document.activeElement).toBe(wrapper.find('button').element);
  });

  it('excludes draft replies from avatars', () => {
    const discussion = createDiscussion({
      notes: [
        { id: 'note-1', note: 'A comment', author: { name: 'Author', avatar_url: 'a.png', id: 1 } },
        {
          id: 'draft-1',
          isDraft: true,
          note: 'Draft',
          author: { name: 'Drafter', avatar_url: 'b.png', id: 2 },
        },
      ],
    });
    createComponent([discussion], false);
    expect(findGutterAvatars()).toHaveLength(1);
  });
});
