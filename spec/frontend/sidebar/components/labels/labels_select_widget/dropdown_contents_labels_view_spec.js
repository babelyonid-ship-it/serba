import {
  GlLoadingIcon,
  GlSearchBoxByType,
  GlDropdownItem,
  GlIntersectionObserver,
} from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import { DEFAULT_DEBOUNCE_AND_THROTTLE_MS } from '~/lib/utils/constants';
import { VARIANT_SIDEBAR } from '~/sidebar/components/labels/labels_select_widget/constants';
import DropdownContentsLabelsView from '~/sidebar/components/labels/labels_select_widget/dropdown_contents_labels_view.vue';
import projectLabelsQuery from '~/sidebar/components/labels/labels_select_widget/graphql/project_labels.query.graphql';
import LabelItem from '~/sidebar/components/labels/labels_select_widget/label_item.vue';
import { mockConfig, workspaceLabelsQueryResponse } from './mock_data';

jest.mock('~/alert');

Vue.use(VueApollo);

const localSelectedLabels = [
  {
    color: '#2f7b2e',
    description: null,
    id: 'gid://gitlab/ProjectLabel/2',
    title: 'Label2',
  },
];

describe('DropdownContentsLabelsView', () => {
  let wrapper;

  const successfulQueryHandler = jest.fn().mockResolvedValue(workspaceLabelsQueryResponse);

  const findFirstLabel = () => wrapper.findAllComponents(GlDropdownItem).at(0);

  const createComponent = ({
    initialState = mockConfig,
    queryHandler = successfulQueryHandler,
    searchKey = '',
  } = {}) => {
    const mockApollo = createMockApollo([[projectLabelsQuery, queryHandler]]);

    wrapper = shallowMount(DropdownContentsLabelsView, {
      apolloProvider: mockApollo,
      provide: {
        variant: VARIANT_SIDEBAR,
      },
      propsData: {
        ...initialState,
        localSelectedLabels,
        searchKey,
        labelCreateType: 'project',
        workspaceType: 'project',
      },
      stubs: {
        GlSearchBoxByType,
      },
    });
  };

  const findLabels = () => wrapper.findAllComponents(LabelItem);
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findObserver = () => wrapper.findComponent(GlIntersectionObserver);

  const findLabelsList = () => wrapper.find('[data-testid="labels-list"]');
  const findNoResultsMessage = () => wrapper.find('[data-testid="no-results"]');

  async function makeObserverAppear() {
    await findObserver().vm.$emit('appear');
  }

  describe('when loading labels', () => {
    it('renders loading icon', async () => {
      createComponent();
      await makeObserverAppear();
      expect(findLoadingIcon().exists()).toBe(true);
    });

    it('does not render labels list', async () => {
      createComponent();
      await makeObserverAppear();
      expect(findLabelsList().exists()).toBe(false);
    });
  });

  describe('when labels are loaded', () => {
    beforeEach(async () => {
      createComponent();
      await makeObserverAppear();
      await waitForPromises();
    });

    it('does not render loading icon', () => {
      expect(findLoadingIcon().exists()).toBe(false);
    });

    it('renders labels list', () => {
      expect(findLabelsList().exists()).toBe(true);
      expect(findLabels()).toHaveLength(2);
    });
  });

  describe('when search is not empty', () => {
    beforeEach(async () => {
      createComponent({
        queryHandler: jest.fn().mockResolvedValue(workspaceLabelsQueryResponse),
        searchKey: 'Label',
      });
      await makeObserverAppear();
      await waitForPromises();
      await nextTick();
    });

    it('first item is highlighted', () => {
      expect(findLabelsList().exists()).toBe(true);
      expect(findFirstLabel().attributes('active')).toBe('true');
    });
  });

  describe('when search returns 0 results', () => {
    beforeEach(async () => {
      createComponent({
        queryHandler: jest.fn().mockResolvedValue({
          data: {
            namespace: {
              labels: {
                nodes: [],
              },
            },
          },
        }),
        searchKey: '123',
      });
      await makeObserverAppear();
      await waitForPromises();
      await nextTick();
    });

    it('shows the no results message', () => {
      expect(findNoResultsMessage().isVisible()).toBe(true);
    });
  });

  describe('when fetching labels failed', () => {
    beforeEach(async () => {
      createComponent({ queryHandler: jest.fn().mockRejectedValue('Houston, we have a problem!') });
      await makeObserverAppear();
      jest.advanceTimersByTime(DEFAULT_DEBOUNCE_AND_THROTTLE_MS);
      await waitForPromises();
    });

    it('calls `createAlert`', () => {
      expect(createAlert).toHaveBeenCalled();
    });
  });

  it('emits an `input` event on label click', async () => {
    createComponent();
    await makeObserverAppear();
    await waitForPromises();
    const event = new MouseEvent('click');
    jest.spyOn(event, 'stopPropagation');
    findFirstLabel().vm.$emit('click', event);

    expect(wrapper.emitted('input')[0][0]).toEqual(expect.arrayContaining(localSelectedLabels));
    expect(wrapper.emitted('label-click')).toEqual([[]]);
    expect(event.stopPropagation).toHaveBeenCalled();
  });

  describe('when a label receives focus', () => {
    let container;
    let first;
    let next;

    beforeEach(async () => {
      createComponent();
      await makeObserverAppear();
      await waitForPromises();
      container = wrapper.find('[data-testid="dropdown-content"]').element;
      container.insertAdjacentHTML(
        'beforeend',
        '<li><button class="is-focused"></button></li><li><button></button></li>',
      );
      [first, next] = container.querySelectorAll('button');
      document.body.appendChild(container);
      first.dispatchEvent(new FocusEvent('focusin', { bubbles: true }));
    });

    it('moves focus past the highlighted first label', () => {
      expect(first.classList).not.toContain('is-focused');
      expect(document.activeElement).toBe(next);
    });
  });

  describe('when component did not appear', () => {
    beforeEach(() => {
      createComponent();
    });

    it('does not trigger query', () => {
      expect(findLoadingIcon().exists()).toBe(false);
      expect(findLabelsList().exists()).toBe(false);
      expect(successfulQueryHandler).not.toHaveBeenCalled();
    });
  });

  describe('public APIs', () => {
    describe('selectFirstItem method', () => {
      it('selects first visible label', async () => {
        createComponent({
          queryHandler: jest.fn().mockResolvedValue(workspaceLabelsQueryResponse),
          searchKey: 'Label',
        });

        await makeObserverAppear();
        await waitForPromises();
        await nextTick();

        wrapper.vm.selectFirstItem();

        expect(wrapper.emitted('input')).toStrictEqual([
          [expect.arrayContaining(localSelectedLabels)],
        ]);
      });
    });
  });
});
