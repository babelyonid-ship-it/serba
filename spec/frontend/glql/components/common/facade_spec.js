import { GlAlert, GlButton, GlIntersectionObserver } from '@gitlab/ui';
import { nextTick } from 'vue';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import GlqlFacade from '~/glql/components/common/facade.vue';
import GlqlActions from '~/glql/components/common/actions.vue';
import GlqlResolver from '~/glql/components/common/resolver.vue';
import GlqlViewSourceModal from '~/glql/components/common/view_source_modal.vue';
import Counter from '~/glql/utils/counter';
import { copyToClipboard } from '~/lib/utils/copy_to_clipboard';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import { copyGLQLContents } from '~/glql/utils/copy_as_gfm';
import { MOCK_ISSUES, MOCK_FIELDS } from '../../mock_data';

jest.mock('~/lib/utils/copy_to_clipboard');
jest.mock('~/glql/utils/copy_as_gfm', () => ({
  copyGLQLContents: jest.fn().mockResolvedValue(),
}));

const MOCK_PARSE_OUTPUT = {
  query: 'query {}',
  config: { display: 'list', title: 'Some title', description: 'Some description' },
  variables: {
    limit: { value: null, type: 'Int' },
    after: { value: null, type: 'String' },
    before: { value: null, type: 'String' },
  },
  fields: MOCK_FIELDS,
};

describe('GlqlFacade', () => {
  let wrapper;
  let toastShow;

  // numGlqlBlocks is a module-level counter shared across instances. Reset it so
  // each test starts fresh and the suite stays independent of test count/order.
  beforeEach(() => {
    GlqlFacade.numGlqlBlocks.reset();
    toastShow = jest.fn();
  });

  const createComponent = async (props = {}, glFeatures = {}) => {
    wrapper = mountExtended(GlqlFacade, {
      propsData: {
        queryKey: 'glql_key',
        queryYaml: 'assignee = "foo"',
        ...props,
      },
      provide: {
        glFeatures,
      },
      mocks: {
        $toast: { show: toastShow },
      },
      stubs: {
        GlqlResolver: true,
      },
    });
    await nextTick();
  };

  const findResolver = () => wrapper.findComponent(GlqlResolver);
  const findCrudComponent = () => wrapper.findComponent(CrudComponent);
  const findContent = () => wrapper.findByTestId('glql-content');

  const triggerIntersectionObserver = async () => {
    wrapper.findComponent(GlIntersectionObserver).vm.$emit('appear');
    await nextTick();
  };

  const emitResolverChange = async (data = {}) => {
    findResolver().vm.$emit('change', {
      loading: false,
      query: MOCK_PARSE_OUTPUT.query,
      config: MOCK_PARSE_OUTPUT.config,
      data: { count: 2, ...MOCK_ISSUES },
      mode: 'standard',
      error: null,
      ...data,
    });
    await nextTick();
  };

  describe('when glqlLoadOnClick feature flag is enabled', () => {
    beforeEach(async () => {
      await createComponent({}, { glqlLoadOnClick: true });
    });

    it('renders the query in a code block', () => {
      expect(wrapper.find('code').text()).toBe('assignee = "foo"');
    });

    it('renders the Load embedded view button', () => {
      expect(wrapper.findComponent(GlButton).text()).toEqual('Load embedded view');
    });

    it('hides the dimmed query from assistive technology and interaction', () => {
      const code = wrapper.find('code');

      expect(code.attributes('inert')).toBeDefined();
    });
  });

  describe('title', () => {
    beforeEach(async () => {
      await createComponent();
      await triggerIntersectionObserver();
    });

    describe('when loading', () => {
      beforeEach(async () => {
        await emitResolverChange({ loading: true, config: {}, data: undefined });
      });

      it('shows skeleton loader', () => {
        expect(findCrudComponent().props('title')).toBe('');
        expect(wrapper.findByTestId('title-skeleton-loader').exists()).toBe(true);
      });
    });

    it('keeps the default title while Load more fetches the next page', async () => {
      await emitResolverChange({ config: {} });
      await emitResolverChange({ loading: true, config: {} });

      expect(findCrudComponent().props('title')).toBe('Embedded view');
      expect(wrapper.findByTestId('title-skeleton-loader').exists()).toBe(false);
    });

    it('shows a title set by the config', async () => {
      const title = 'facade';
      await emitResolverChange({ config: { title } });

      expect(findCrudComponent().props('title')).toBe(title);
    });

    it.each(['table', 'list', 'orderedList', 'stat', 'columnChart', 'lineChart', undefined])(
      'shows a generic default title for display type: %s',
      async (display) => {
        await emitResolverChange({ config: { display } });

        expect(findCrudComponent().props('title')).toBe('Embedded view');
      },
    );
  });

  describe('content padding', () => {
    beforeEach(async () => {
      await createComponent();
      await triggerIntersectionObserver();
    });

    it.each(['stat', 'columnChart', 'lineChart'])(
      'insets block display "%s" so the card owns its padding',
      async (display) => {
        await emitResolverChange({ config: { display } });

        expect(findContent().classes()).toEqual(['gl-px-5', 'gl-py-5']);
      },
    );

    it.each(['list', 'orderedList', 'table'])(
      'renders full-bleed display "%s" without padding',
      async (display) => {
        await emitResolverChange({ config: { display } });

        expect(findContent().classes()).toEqual([]);
      },
    );
  });

  describe('when the query includes a collapsed flag', () => {
    beforeEach(async () => {
      await createComponent({
        queryYaml: 'query: assignee = "foo"\n collapsed: true',
      });
      await triggerIntersectionObserver();
      await emitResolverChange({
        config: { ...MOCK_PARSE_OUTPUT.config, collapsed: true },
      });
    });

    it('renders the crud component as collapsed', () => {
      expect(wrapper.findComponent(CrudComponent).props('collapsed')).toBe(true);
    });

    describe('when the crud component dispatches an expanded event', () => {
      beforeEach(() => {
        wrapper.findComponent(CrudComponent).vm.$emit('expanded');
      });

      it('sets crud component state to not collapsed', () => {
        expect(wrapper.findComponent(CrudComponent).props('collapsed')).toBe(false);
      });

      describe('and later a collapsed event', () => {
        beforeEach(() => {
          wrapper.findComponent(CrudComponent).vm.$emit('collapsed');
        });

        it('sets state to collapsed', () => {
          expect(wrapper.findComponent(CrudComponent).props('collapsed')).toBe(true);
        });
      });
    });
  });

  describe('when the query is successful', () => {
    beforeEach(async () => {
      await createComponent();
      await triggerIntersectionObserver();
      await emitResolverChange();
    });

    it('renders crud component in expanded state', () => {
      const crudComponent = wrapper.findComponent(CrudComponent);
      expect(crudComponent.props('title')).toBe('Some title');
      expect(crudComponent.props('description')).toBe('Some description');
      expect(crudComponent.props('count')).toBe(2);

      expect(crudComponent.props('collapsed')).toBe(false);
    });

    it('hides the item count in analytics mode instead of showing zero', async () => {
      await emitResolverChange({ mode: 'analytics', data: { count: 1, nodes: [{}] } });

      expect(findCrudComponent().props('count')).toBe(null);
      expect(findCrudComponent().props('showZeroCount')).toBe(false);
      expect(wrapper.findByTestId('crud-count').exists()).toBe(false);
    });

    it('renders actions', () => {
      expect(wrapper.findComponent(GlqlActions).props()).toEqual({
        showCopyContents: true,
      });
    });

    describe('view source modal', () => {
      const findViewSourceModal = () => wrapper.findComponent(GlqlViewSourceModal);

      it('passes the query and view title to the modal', () => {
        expect(findViewSourceModal().props()).toMatchObject({
          query: 'assignee = "foo"',
          title: 'Some title',
        });
      });

      it('is hidden until the view source action is triggered', async () => {
        expect(findViewSourceModal().props('visible')).toBe(false);

        wrapper.findComponent(GlqlActions).vm.$emit('view-source');
        await nextTick();

        expect(findViewSourceModal().props('visible')).toBe(true);
      });

      describe('when the modal reports it has been dismissed', () => {
        beforeEach(async () => {
          wrapper.findComponent(GlqlActions).vm.$emit('view-source');
          await nextTick();
          findViewSourceModal().vm.$emit('change', false);
          await nextTick();
        });

        it('closes', () => {
          expect(findViewSourceModal().props('visible')).toBe(false);
        });
      });
    });

    it('copies the query wrapped in a glql block on copy source event', () => {
      wrapper.findComponent(GlqlActions).vm.$emit('copy-source');

      expect(copyToClipboard).toHaveBeenCalledWith('```glql\nassignee = "foo"\n```', document.body);
    });

    it('shows a success toast after copying the source', async () => {
      copyToClipboard.mockResolvedValueOnce();

      wrapper.findComponent(GlqlActions).vm.$emit('copy-source');
      await waitForPromises();

      expect(toastShow).toHaveBeenCalledWith('Source copied to clipboard');
    });

    describe('when copying the source fails', () => {
      beforeEach(async () => {
        copyToClipboard.mockRejectedValueOnce(new Error('copy failed'));
        wrapper.findComponent(GlqlActions).vm.$emit('copy-source');
        await waitForPromises();
      });

      it('shows an error toast', () => {
        expect(toastShow).toHaveBeenCalledWith('Failed to copy source to clipboard');
      });
    });

    it('renders a footer text', () => {
      expect(wrapper.text()).toContain('Embedded view powered by GLQL');
    });

    it('shows a "No data" message if the list of items provided is empty', async () => {
      await createComponent();
      await triggerIntersectionObserver();
      await emitResolverChange({ data: { count: 0, nodes: [] } });

      expect(wrapper.text()).toContain('No data found for this query');
    });

    it('reloads the query on reload event', async () => {
      const oldResolver = findResolver();

      wrapper.findComponent(GlqlActions).vm.$emit('reload');
      await nextTick();

      expect(oldResolver.exists()).toBe(false);
      expect(findResolver().exists()).toBe(true);
    });

    describe('when the query changes', () => {
      let oldResolver;

      beforeEach(async () => {
        oldResolver = findResolver();
        await wrapper.setProps({ queryYaml: 'assignee = "bar"' });
        await nextTick();
      });

      it('remounts the resolver', () => {
        expect(oldResolver.exists()).toBe(false);
        expect(findResolver().exists()).toBe(true);
        expect(findResolver().props('glqlQuery')).toBe('assignee = "bar"');
      });
    });
  });

  describe('when the query results in a timeout (503) error', () => {
    beforeEach(async () => {
      await createComponent();
      await triggerIntersectionObserver();
      await emitResolverChange({ error: { networkError: { statusCode: 503 } } });
    });

    it('displays timeout error alert', () => {
      const alert = wrapper.findComponent(GlAlert);
      expect(alert.exists()).toBe(true);
      expect(alert.props('variant')).toBe('warning');
      expect(alert.text()).toContain(
        'Embedded view timed out. Add more filters to reduce the number of results.',
      );
      expect(alert.props('primaryButtonText')).toBe('Retry');
    });

    describe('when primary action of timeout error alert is triggered', () => {
      let oldResolver;

      beforeEach(async () => {
        oldResolver = findResolver();
        const alert = wrapper.findComponent(GlAlert);
        alert.vm.$emit('primary-action');
        await nextTick();
      });

      it('creates a new resolver to retry the query', () => {
        expect(oldResolver.exists()).toBe(false);
        expect(findResolver().exists()).toBe(true);
      });
    });
  });

  describe('when the query results in a forbidden (403) error', () => {
    beforeEach(async () => {
      await createComponent();
      await triggerIntersectionObserver();
      await emitResolverChange({ error: { networkError: { statusCode: 403 } } });
    });

    it('displays forbidden error alert', () => {
      const alert = wrapper.findComponent(GlAlert);
      expect(alert.exists()).toBe(true);
      expect(alert.props('variant')).toBe('danger');
      expect(alert.text()).toContain('You do not have permission to view this embedded view.');
    });
  });

  describe('when a GraphQL error says the user is not authorized', () => {
    const message = 'Reading these metrics is not authorized for this group';

    beforeEach(async () => {
      await createComponent();
      await triggerIntersectionObserver();
      await emitResolverChange({ error: { message, graphQLErrors: [{ message }] } });
    });

    it('shows its own message', () => {
      const alert = wrapper.findComponent(GlAlert);
      expect(alert.props('variant')).toBe('warning');
      expect(alert.text()).toContain(message);
    });
  });

  describe('when the query is paused after repeated timeouts', () => {
    const findAlert = () => wrapper.findComponent(GlAlert);

    beforeEach(async () => {
      await createComponent();
      await triggerIntersectionObserver();
      await emitResolverChange({
        error: {
          networkError: {
            statusCode: 403,
            result: {
              errors: [
                {
                  message:
                    'Query temporarily blocked due to repeated timeouts. Please try again later or narrow your search scope.',
                },
              ],
            },
          },
        },
      });
    });

    it('explains the pause and offers a retry', () => {
      expect(findAlert().props()).toMatchObject({ variant: 'warning', primaryButtonText: 'Retry' });
      expect(findAlert().text()).toContain(
        'This embedded view timed out too often and is paused for up to 15 minutes. Add filters to narrow it, or try again later.',
      );
    });
  });

  describe('when the query is rate limited', () => {
    const findAlert = () => wrapper.findComponent(GlAlert);
    const rateLimited = (retryAfter) => ({
      networkError: { statusCode: 429, response: { headers: { get: () => retryAfter } } },
    });

    beforeEach(async () => {
      await createComponent();
      await triggerIntersectionObserver();
    });

    describe.each`
      description                  | error
      ${'with a long Retry-After'} | ${rateLimited('900')}
      ${'without a Retry-After'}   | ${rateLimited(null)}
    `('$description', ({ error }) => {
      beforeEach(async () => {
        await emitResolverChange({ error });
      });

      it('displays a rate limit alert with a retry action', () => {
        expect(findAlert().props()).toMatchObject({
          variant: 'warning',
          primaryButtonText: 'Retry',
        });
        expect(findAlert().text()).toContain('Embedded view was rate limited. Try again later.');
      });

      describe('when the retry action is triggered', () => {
        let oldResolver;

        beforeEach(async () => {
          oldResolver = findResolver();
          findAlert().vm.$emit('primary-action');
          await nextTick();
        });

        it('creates a new resolver', () => {
          expect(oldResolver.exists()).toBe(false);
          expect(findResolver().exists()).toBe(true);
        });
      });

      describe('when the query changes', () => {
        beforeEach(async () => {
          await wrapper.setProps({ queryYaml: 'assignee = "bar"' });
        });

        it('drops the alert and runs the new query', () => {
          expect(findAlert().exists()).toBe(false);
          expect(findResolver().props('glqlQuery')).toBe('assignee = "bar"');
        });
      });
    });

    describe('with a short Retry-After', () => {
      beforeEach(async () => {
        await emitResolverChange({ error: rateLimited('2'), data: undefined });
      });

      it('shows no alert while it waits', () => {
        expect(findAlert().exists()).toBe(false);
      });

      it('shows a loading skeleton and no count while it waits', async () => {
        expect(wrapper.findByTestId('retry-skeleton-loader').exists()).toBe(true);
        expect(wrapper.findByTestId('crud-count').exists()).toBe(false);

        jest.advanceTimersByTime(2000);
        await nextTick();

        expect(wrapper.findByTestId('retry-skeleton-loader').exists()).toBe(false);
      });

      it('creates a new resolver once the delay has passed', async () => {
        jest.advanceTimersByTime(1999);
        await nextTick();
        expect(findResolver().exists()).toBe(false);

        jest.advanceTimersByTime(1);
        await nextTick();
        expect(findResolver().exists()).toBe(true);
      });

      describe('when the automatic retry is rate limited again', () => {
        beforeEach(async () => {
          jest.advanceTimersByTime(2000);
          await nextTick();
          await emitResolverChange({ loading: true, data: undefined });
          await emitResolverChange({ error: rateLimited('2'), data: undefined });
        });

        it('displays the rate limit alert instead of retrying again', () => {
          expect(findAlert().text()).toContain('Embedded view was rate limited. Try again later.');
          expect(jest.getTimerCount()).toBe(0);
        });
      });

      describe('when a later query is rate limited after a success', () => {
        beforeEach(async () => {
          jest.advanceTimersByTime(2000);
          await nextTick();
          await emitResolverChange();
          wrapper.findComponent(GlqlActions).vm.$emit('reload');
          await nextTick();
          await emitResolverChange({ error: rateLimited('2'), data: undefined });
        });

        it('retries automatically again', () => {
          expect(findAlert().exists()).toBe(false);
          expect(jest.getTimerCount()).toBe(1);
        });
      });

      describe('when the query changes during the wait', () => {
        beforeEach(async () => {
          await wrapper.setProps({ queryYaml: 'assignee = "bar"' });
        });

        it('drops the pending retry and runs the new query', () => {
          expect(jest.getTimerCount()).toBe(0);
          expect(wrapper.findByTestId('retry-skeleton-loader').exists()).toBe(false);
          expect(findResolver().props('glqlQuery')).toBe('assignee = "bar"');
        });

        describe('when the new query is rate limited', () => {
          beforeEach(async () => {
            await emitResolverChange({ error: rateLimited('2'), data: undefined });
          });

          it('retries the new query automatically', () => {
            expect(jest.getTimerCount()).toBe(1);
          });
        });
      });

      describe('when the view is reloaded during the wait', () => {
        beforeEach(async () => {
          wrapper.findComponent(GlqlActions).vm.$emit('reload');
          await nextTick();
        });

        it('cancels the automatic retry', async () => {
          const reloadedResolver = findResolver();

          jest.advanceTimersByTime(2000);
          await nextTick();

          expect(reloadedResolver.exists()).toBe(true);
        });
      });

      describe('when the view is destroyed during the wait', () => {
        beforeEach(() => {
          wrapper.destroy();
        });

        it('cancels the automatic retry', () => {
          expect(jest.getTimerCount()).toBe(0);
        });
      });
    });
  });

  describe('when the query results in a syntax error', () => {
    beforeEach(async () => {
      await createComponent();
      await triggerIntersectionObserver();
      await emitResolverChange({ error: new Error('Syntax error: Unexpected `=`') });
    });

    it('displays error alert on query failure, formatted by marked', () => {
      const alert = wrapper.findComponent(GlAlert);
      expect(alert.exists()).toBe(true);
      expect(alert.props('variant')).toBe('warning');
      expect(alert.find('ul li').html()).toMatchInlineSnapshot(`
<li>
  Syntax error: Unexpected
  <code>
    =
  </code>
</li>
`);
    });
  });

  describe('when a page turn fails', () => {
    const findAlert = () => wrapper.findComponent(GlAlert);
    const findPageErrorAlert = () => wrapper.findComponentByTestId('page-error-alert');
    const data = { count: 4, nodes: [{ id: 1 }] };
    const rateLimited = (retryAfter) => ({
      networkError: { statusCode: 429, response: { headers: { get: () => retryAfter } } },
    });

    beforeEach(async () => {
      jest.spyOn(Sentry, 'captureException');
      await createComponent();
      await triggerIntersectionObserver();
    });

    describe('with an unexpected error', () => {
      const pageError = new Error('Something went wrong');
      let resolver;

      beforeEach(async () => {
        resolver = findResolver();
        await emitResolverChange({ data, pageError });
      });

      it('keeps the rows on screen', () => {
        expect(findCrudComponent().exists()).toBe(true);
        expect(findResolver().vm).toBe(resolver.vm);
      });

      it('shows an alert under the rows', () => {
        expect(findContent().element.nextElementSibling).toBe(findPageErrorAlert().element);
        expect(findPageErrorAlert().text()).toBe(
          "The next page of this embedded view couldn't be loaded. Try again.",
        );
        expect(toastShow).not.toHaveBeenCalled();
      });

      it('reports it to Sentry', () => {
        expect(Sentry.captureException).toHaveBeenCalledWith(pageError);
      });

      describe('when dismissed', () => {
        beforeEach(async () => {
          findPageErrorAlert().vm.$emit('dismiss');
          await nextTick();
        });

        it('hides the alert', () => {
          expect(findPageErrorAlert().exists()).toBe(false);
        });
      });

      it('hides the alert once the user turns the page again', async () => {
        await emitResolverChange({ data, loading: true });

        expect(findPageErrorAlert().exists()).toBe(false);
      });
    });

    it.each`
      category                | pageError                                                                                                | message
      ${'a timeout'}          | ${{ networkError: { statusCode: 503 } }}                                                                 | ${'Embedded view timed out. Add more filters to reduce the number of results.'}
      ${'a paused query'}     | ${{ networkError: { statusCode: 403, result: { errors: [{ message: 'Query temporarily blocked' }] } } }} | ${'This embedded view timed out too often and is paused for up to 15 minutes. Add filters to narrow it, or try again later.'}
      ${'a long Retry-After'} | ${rateLimited('120')}                                                                                    | ${'Embedded view was rate limited. Try again later.'}
    `(
      'explains $category in the alert under the rows, without reporting it',
      async ({ pageError, message }) => {
        await emitResolverChange({ data, pageError });

        expect(findCrudComponent().exists()).toBe(true);
        expect(findPageErrorAlert().text()).toBe(message);
        expect(Sentry.captureException).not.toHaveBeenCalled();
      },
    );

    describe('when both error and pageError are set', () => {
      beforeEach(async () => {
        await emitResolverChange({
          data,
          error: new Error('The query failed'),
          pageError: new Error('The page turn failed'),
        });
      });

      it('shows the error instead of the page error', () => {
        expect(findAlert().text()).toContain('The query failed');
        expect(findPageErrorAlert().exists()).toBe(false);
      });
    });

    // A reload would remount the resolver at the first page and drop every page loaded so far.
    describe('when it is rate limited with a short Retry-After', () => {
      let resolver;

      beforeEach(async () => {
        resolver = findResolver();
        await emitResolverChange({ data, pageError: rateLimited('2') });
      });

      it('keeps the rows and does not retry automatically', async () => {
        expect(wrapper.findByTestId('retry-skeleton-loader').exists()).toBe(false);
        expect(jest.getTimerCount()).toBe(0);

        jest.advanceTimersByTime(2000);
        await nextTick();

        expect(findResolver().vm).toBe(resolver.vm);
      });

      it('shows the rate limit alert under the rows', () => {
        expect(findPageErrorAlert().text()).toBe(
          'Embedded view was rate limited. Try again later.',
        );
      });
    });

    it('does not give the view another automatic retry after a failed page turn', async () => {
      await emitResolverChange({ error: rateLimited('2'), data: undefined });
      jest.advanceTimersByTime(2000);
      await nextTick();

      await emitResolverChange({ data, pageError: new Error('Something went wrong') });
      await emitResolverChange({ error: rateLimited('2'), data: undefined });

      expect(findAlert().text()).toContain('Embedded view was rate limited. Try again later.');
      expect(jest.getTimerCount()).toBe(0);
    });
  });

  describe('when number of GLQL blocks on page exceeds the limit', () => {
    beforeEach(async () => {
      // Simulate exceeding the limit
      jest.spyOn(Counter.prototype, 'increment').mockImplementation(() => {
        throw new Error('Counter exceeded max value');
      });

      await createComponent();
      await triggerIntersectionObserver();
    });

    it('displays limit error alert after exceeding embedded view block limit', () => {
      const alert = wrapper.findComponent(GlAlert);
      expect(alert.exists()).toBe(true);
      expect(alert.props('variant')).toBe('warning');
      expect(alert.text()).toContain(
        'Only 20 embedded views can be automatically displayed on a page. Click the button below to manually display this view.',
      );
      expect(alert.props('primaryButtonText')).toBe('Display view');
    });

    describe('when primary action of limit error alert is triggered', () => {
      let oldResolver;

      beforeEach(async () => {
        oldResolver = findResolver();
        const alert = wrapper.findComponent(GlAlert);
        alert.vm.$emit('primary-action');
        await nextTick();
      });

      it('creates a new resolver to retry the query', () => {
        expect(oldResolver.exists()).toBe(false);
        expect(findResolver().exists()).toBe(true);
      });
    });
  });

  describe('when "Copy contents" is triggered', () => {
    const config = { display: 'columnChart', title: 'Data view' };
    const data = { count: 1, nodes: [{ language: 'ruby', totalCount: 21 }] };
    const fields = [
      { key: 'language', label: 'Language', type: 'dimension' },
      { key: 'totalCount', label: 'Total count', type: 'metric' },
    ];

    beforeEach(async () => {
      await createComponent();
      await triggerIntersectionObserver();
      await emitResolverChange({ config, data, fields });

      wrapper.findComponent(GlqlActions).vm.$emit('copy-as-gfm');
    });

    it('copies the view with the state the resolver last reported', () => {
      expect(copyGLQLContents).toHaveBeenCalledWith({
        config,
        data,
        fields,
        el: findResolver().element,
      });
    });
  });
});
