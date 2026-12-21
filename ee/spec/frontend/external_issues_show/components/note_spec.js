import { shallowMount } from '@vue/test-utils';
import JiraIssueNote from 'ee/external_issues_show/components/note.vue';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';

import { mockExternalIssueComment } from '../mock_data';

describe('JiraIssuesNote', () => {
  let wrapper;

  const findTimeAgoLink = () => wrapper.findByTestId('time-ago-link');
  const findBadgesContainer = () => wrapper.findByTestId('badges-container');
  const findAuthorUsernameLink = () => wrapper.findByTestId('author-username');

  const createComponent = ({ props, slots } = {}) => {
    wrapper = extendedWrapper(
      shallowMount(JiraIssueNote, {
        propsData: {
          authorName: mockExternalIssueComment.author.name,
          authorWebUrl: mockExternalIssueComment.author.web_url,
          authorAvatarUrl: mockExternalIssueComment.author.avatar_url,
          noteCreatedAt: mockExternalIssueComment.created_at,
          noteBodyHtml: mockExternalIssueComment.body_html,
          ...props,
        },
        slots,
      }),
    );
  };

  describe('template', () => {
    it('renders note', () => {
      createComponent();

      expect(wrapper.html()).toMatchSnapshot();
    });

    describe.each`
      id           | expectedTimeAgoHref
      ${undefined} | ${'#'}
      ${'1234'}    | ${'#1234'}
    `('when id is $id', ({ id, expectedTimeAgoHref }) => {
      beforeEach(() => {
        createComponent({ props: { id } });
      });

      it(`sets "time ago" link to ${expectedTimeAgoHref}`, () => {
        expect(findTimeAgoLink().attributes('href')).toBe(expectedTimeAgoHref);
      });
    });

    describe('with badge slot', () => {
      it('renders slot content', () => {
        createComponent({ slots: { badges: 'testing badges content' } });

        expect(findBadgesContainer().html()).toContain('testing badges content');
      });
    });

    describe('with author username', () => {
      it('renders slot content', () => {
        createComponent({ props: { authorUsername: 'testuser' } });

        expect(findAuthorUsernameLink().html()).toContain('testuser');
      });
    });
  });
});
