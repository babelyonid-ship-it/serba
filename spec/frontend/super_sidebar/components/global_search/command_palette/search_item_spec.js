import { GlAvatar } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SearchItem from '~/super_sidebar/components/global_search/command_palette/search_item.vue';
import HighlightedText from '~/vue_shared/components/highlighted_text.vue';
import { getFormattedItem } from '~/super_sidebar/components/global_search/utils';
import { linksReducer } from '~/super_sidebar/components/global_search/command_palette/utils';
import { USERS, LINKS, PROJECT, ISSUE } from './mock_data';

const mockUser = getFormattedItem(USERS[0]);
const mockCommand = LINKS.reduce(linksReducer, [])[1];
const mockProject = getFormattedItem(PROJECT);
const mockIssue = getFormattedItem(ISSUE);

describe('SearchItem', () => {
  let wrapper;

  const createComponent = (item) => {
    wrapper = shallowMountExtended(SearchItem, {
      propsData: {
        item,
        searchQuery: 'root',
      },
    });
  };

  const findAvatar = () => wrapper.findComponent(GlAvatar);
  const findIcon = () => wrapper.findComponentByTestId('icon');
  const findNamespace = () => wrapper.findByTestId('namespace');
  const findNamespaceBullet = () => wrapper.findByTestId('namespace-bullet');

  it.each([mockUser, mockCommand, mockProject, mockIssue])('should render the item', (item) => {
    createComponent(item);

    expect(wrapper.element).toMatchSnapshot();
  });

  describe('item rendering', () => {
    describe('when avatar_url is provided', () => {
      let item;
      beforeEach(() => {
        item = {
          text: 'Test Item',
          avatar_url: 'https://example.com/avatar.png',
          entity_id: 123,
          entity_name: 'Test Entity',
        };
        createComponent(item);
      });

      it('should render avatar', () => {
        expect(findAvatar().props('src')).toBe(item.avatar_url);
        expect(findAvatar().props('entityId')).toBe(item.entity_id);
        expect(findAvatar().props('entityName')).toBe(item.entity_name);
        expect(findAvatar().props('size')).toBe(16);
        expect(findAvatar().attributes('aria-hidden')).toBe('true');
      });
    });

    describe('when avatar_url is undefined', () => {
      beforeEach(() => {
        const item = {
          text: 'Test Item',
        };
        createComponent(item);
      });

      it('should not render avatar', () => {
        expect(findAvatar().exists()).toBe(false);
      });
    });

    describe('when icon is present', () => {
      let item;
      beforeEach(() => {
        item = {
          icon: 'search-results',
          text: 'Test Item',
        };
        createComponent(item);
      });

      it('should render icon', () => {
        expect(findIcon().props('name')).toBe(item.icon);
      });
    });

    describe('when icon is not present', () => {
      beforeEach(() => {
        const item = {
          text: 'Test Item',
        };
        createComponent(item);
      });

      it('should not render icon', () => {
        expect(findIcon().exists()).toBe(false);
      });
    });

    describe('when namespace is present', () => {
      beforeEach(() => {
        createComponent({
          text: 'Test Item',
          namespace: 'test-namespace',
        });
      });

      it('should render namespace', () => {
        expect(findNamespaceBullet().exists()).toBe(true);

        const namespaceHighlight = wrapper.findComponentByTestId('namespace');
        expect(namespaceHighlight.props('text')).toBe('test-namespace');
        expect(namespaceHighlight.props('match')).toBe('root');
      });
    });

    describe('when namespace is not present', () => {
      beforeEach(() => {
        createComponent({
          text: 'Test Item',
        });
      });

      it('should not render namespace', () => {
        expect(findNamespaceBullet().exists()).toBe(false);
        expect(findNamespace().exists()).toBe(false);
      });
    });

    it('renders HighlightedText with item text and searchQuery as match', () => {
      createComponent(mockProject);

      const highlightedText = wrapper.findComponent(HighlightedText);
      expect(highlightedText.exists()).toBe(true);
      expect(highlightedText.props('text')).toBe(mockProject.text);
      expect(highlightedText.props('match')).toBe('root');
    });
  });
});
