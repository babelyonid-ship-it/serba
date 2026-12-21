import { GlLink, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import AgentFlowLinkedItemsList from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_linked_items_list.vue';

const author = {
  id: 'gid://gitlab/User/7',
  name: 'Ada Lovelace',
  webPath: '/ada',
  avatarUrl: '/ada.png',
};
const sessionItem = {
  id: 'gid://gitlab/Ai::DuoWorkflows::Workflow/2',
  icon: 'tanuki-ai',
  text: 'Session #2',
  href: '/project/-/automate/agent-sessions/2',
  route: { name: 'show', params: { id: '2' } },
};
const mergeRequestItem = {
  id: 'gid://gitlab/MergeRequest/3',
  icon: 'git-merge',
  text: '!3 Fix the thing',
  title: 'Fix the thing',
  reference: '!3',
  href: '/project/-/merge_requests/3',
  status: { is: 'gl-badge', props: { variant: 'info' }, text: 'Merged' },
  author,
  authorMessage: 'Created by %{author}',
};
const rows = [
  { id: 'linked-items-source', label: 'Source', items: [sessionItem] },
  { id: 'linked-items-created', label: 'Created', items: [mergeRequestItem] },
];

describe('AgentFlowLinkedItemsList', () => {
  let wrapper;
  let mockRouter;

  const createComponent = () => {
    mockRouter = { push: jest.fn() };
    wrapper = shallowMountExtended(AgentFlowLinkedItemsList, {
      propsData: { rows },
      mocks: { $router: mockRouter },
      stubs: { GlSprintf },
    });
  };

  const findRowLinks = (rowId) => wrapper.findByTestId(rowId).findAllComponents(GlLink);

  beforeEach(() => {
    createComponent();
  });

  it('renders a heading for each row', () => {
    expect(wrapper.findAll('h3').wrappers.map((h) => h.text())).toEqual(['Source', 'Created']);
  });

  it('renders an item with its title, reference, status and author', () => {
    const item = wrapper.findByTestId('linked-items-created');

    expect(findRowLinks('linked-items-created').at(0).text()).toBe('Fix the thing');
    expect(findRowLinks('linked-items-created').at(0).attributes('href')).toBe(
      mergeRequestItem.href,
    );
    expect(item.text()).toContain('!3');
    expect(item.findByTestId('linked-item-status').text()).toBe('Merged');
    expect(item.findByTestId('linked-item-author').text()).toContain('Created by');
    expect(item.findByTestId('linked-item-author').text()).toContain('Ada Lovelace');
  });

  describe('when the title of an item with a route is clicked', () => {
    it('opens the route in the app', () => {
      const event = { preventDefault: jest.fn() };

      findRowLinks('linked-items-source').at(0).vm.$emit('click', event);

      expect(event.preventDefault).toHaveBeenCalled();
      expect(mockRouter.push).toHaveBeenCalledWith(sessionItem.route);
    });
  });

  describe('when the title of an item without a route is clicked', () => {
    it('follows the link', () => {
      const event = { preventDefault: jest.fn() };

      findRowLinks('linked-items-created').at(0).vm.$emit('click', event);

      expect(event.preventDefault).not.toHaveBeenCalled();
      expect(mockRouter.push).not.toHaveBeenCalled();
    });
  });
});
