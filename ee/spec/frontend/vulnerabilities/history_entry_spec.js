import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import EventItem from 'ee/vue_shared/security_reports/components/event_item.vue';
import HistoryEntry from 'ee/vulnerabilities/components/history_entry.vue';

describe('History Entry', () => {
  let wrapper;

  const systemNote = {
    system: true,
    id: 1,
    body: 'changed vulnerability status to [dismissed](https://example.com)',
    bodyHtml: '<p>changed vulnerability status to <a href="https://example.com">dismissed</a></p>',
    systemNoteIconName: 'cancel',
    createdAt: '2021-08-25T16:19:10Z',
    updatedAt: '2021-08-25T16:21:18Z',
    author: {
      name: 'author name',
      username: 'author username',
      status_tooltip_html: '<span class="status">status_tooltip_html</span>',
    },
  };

  const commentNote = {
    id: 2,
    body: 'some note',
    author: {},
  };

  const createWrapper = (notes = [], { glFeatures = {}, readOnly = false } = {}) => {
    const discussion = { notes };

    wrapper = shallowMountExtended(HistoryEntry, {
      propsData: {
        discussion,
        readOnly,
      },
      provide: { glFeatures },
      stubs: { EventItem },
    });
  };

  const eventItem = () => wrapper.findComponent(EventItem);
  const newComment = () => wrapper.findByTestId('new-comment');
  const existingComments = () => wrapper.findAllComponentsByTestId('existing-comment');
  const commentAt = (index) => existingComments().at(index);

  it('passes the expected values to the event item component', () => {
    createWrapper([systemNote]);

    expect(eventItem().html()).toContain(
      'changed vulnerability status to <a href="https://example.com">dismissed</a>',
    );
    expect(eventItem().props()).toMatchObject({
      id: systemNote.id,
      author: systemNote.author,
      createdAt: systemNote.createdAt,
      iconName: systemNote.systemNoteIconName,
      isSystemNote: true,
    });
  });

  it('does not show anything if there are no notes', () => {
    createWrapper();

    expect(wrapper.find('*').exists()).toBe(false);
  });

  describe('when the discussion has comments but no system note', () => {
    describe('when the vulnerabilityTopLevelComments flag is disabled', () => {
      beforeEach(() => {
        createWrapper([commentNote]);
      });

      it('does not show anything', () => {
        expect(wrapper.find('*').exists()).toBe(false);
      });
    });

    describe('when the vulnerabilityTopLevelComments flag is enabled', () => {
      beforeEach(() => {
        createWrapper([commentNote], { glFeatures: { vulnerabilityTopLevelComments: true } });
      });

      it('displays the comments as rows on the feed', () => {
        expect(existingComments()).toHaveLength(1);
        expect(commentAt(0).props()).toMatchObject({ comment: commentNote, feedAligned: true });
      });

      it('does not show an event item or the add comment button', () => {
        expect(eventItem().exists()).toBe(false);
        expect(newComment().exists()).toBe(false);
      });
    });
  });

  it('shows the add comment button where there are no comments', () => {
    createWrapper([systemNote]);

    expect(newComment().exists()).toBe(true);
    expect(existingComments()).toHaveLength(0);
  });

  describe('when there are comments', () => {
    let commentNoteClone;

    beforeEach(() => {
      commentNoteClone = { ...commentNote, id: 3, note: 'different note' };
      createWrapper([systemNote, commentNote, commentNoteClone]);
    });

    it('displays comments', () => {
      expect(newComment().exists()).toBe(false);
      expect(existingComments()).toHaveLength(2);
      expect(commentAt(0).props('comment')).toEqual(commentNote);
      expect(commentAt(1).props('comment')).toEqual(commentNoteClone);
      expect(commentAt(0).props('feedAligned')).toBe(false);
    });
  });

  describe('when readOnly is true', () => {
    it('hides the add comment button', () => {
      createWrapper([systemNote], { readOnly: true });

      expect(eventItem().exists()).toBe(true);
      expect(newComment().exists()).toBe(false);
    });

    it('passes readOnly through to existing comments', () => {
      createWrapper([systemNote, commentNote], { readOnly: true });

      expect(existingComments()).toHaveLength(1);
      expect(commentAt(0).props('readOnly')).toBe(true);
    });
  });
});
