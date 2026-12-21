import { shallowMount } from '@vue/test-utils';
import MockAdapter from 'axios-mock-adapter';
import { nextTick } from 'vue';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import RelatedIssues from 'ee/vulnerabilities/components/related_issues.vue';
import { createAlert } from '~/alert';
import { TYPE_ISSUE } from '~/issues/constants';
import axios from '~/lib/utils/axios_utils';
import { HTTP_STATUS_OK, HTTP_STATUS_SERVICE_UNAVAILABLE } from '~/lib/utils/http_status';
import { visitUrl } from '~/lib/utils/url_utility';
import RelatedIssuesBlock from '~/related_issues/components/related_issues_block.vue';
import { PathIdSeparator } from '~/related_issues/constants';

jest.mock('~/alert');
jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

const mockAxios = new MockAdapter(axios);

describe('Vulnerability related issues component', () => {
  let wrapper;

  const propsData = {
    endpoint: 'endpoint',
    projectPath: 'project/path',
    helpPath: 'help/path',
    canModifyRelatedIssues: true,
  };

  const vulnerabilityId = 5131;
  const newIssueUrl = '/new/issue';
  const projectFingerprint = 'project-fingerprint';
  const issue1 = { id: 3, vulnerabilityLinkId: 987 };
  const issue2 = { id: 25, vulnerabilityLinkId: 876 };

  const createWrapper = ({ provide = {}, stubs = {} } = {}) => {
    wrapper = shallowMount(RelatedIssues, {
      propsData,
      provide: {
        vulnerabilityId,
        projectFingerprint,
        newIssueUrl,
        ...provide,
      },
      stubs: {
        CrudComponent,
        ...stubs,
      },
    });
  };

  const relatedIssuesBlock = () => wrapper.findComponent(RelatedIssuesBlock);
  const blockProp = (prop) => relatedIssuesBlock().props(prop);
  const blockEmit = (eventName, data) => relatedIssuesBlock().vm.$emit(eventName, data);
  const findCreateIssueButton = () => wrapper.findComponent({ ref: 'createIssue' });

  afterEach(() => {
    mockAxios.reset();
  });

  it('passes the expected props to the RelatedIssuesBlock component', async () => {
    window.gl = { GfmAutoComplete: { dataSources: {} } };
    mockAxios.onGet(propsData.endpoint).replyOnce(HTTP_STATUS_OK, [issue1, issue2]);
    createWrapper();
    await axios.waitForAll();

    blockEmit('show-form');
    blockEmit('add-issuable-form-input', {
      untouchedRawReferences: ['#1', '#2'],
      touchedReference: 'input value',
    });
    await nextTick();

    expect(relatedIssuesBlock().props()).toMatchObject({
      helpPath: propsData.helpPath,
      isFetching: false,
      isSubmitting: false,
      relatedIssues: [issue1, issue2],
      canAdmin: propsData.canModifyRelatedIssues,
      pendingReferences: ['#1', '#2'],
      isFormVisible: true,
      inputValue: 'input value',
      autoCompleteSources: window.gl.GfmAutoComplete.dataSources,
      issuableType: TYPE_ISSUE,
      pathIdSeparator: PathIdSeparator.Issue,
      showCategorizedIssues: false,
      headerText: 'Related issues',
      addButtonText: 'Add existing issue',
    });
  });

  describe('fetch related issues', () => {
    it('sets isFetching while related issues are fetched', async () => {
      mockAxios.onGet(propsData.endpoint).replyOnce(HTTP_STATUS_OK, []);
      createWrapper();

      expect(blockProp('isFetching')).toBe(true);

      await axios.waitForAll();

      expect(blockProp('isFetching')).toBe(false);
    });

    describe('when the component is created', () => {
      beforeEach(async () => {
        mockAxios.onGet(propsData.endpoint).replyOnce(HTTP_STATUS_OK, [issue1, issue2]);
        createWrapper();
        await axios.waitForAll();
      });

      it('fetches related issues', () => {
        expect(mockAxios.history.get).toHaveLength(1);
        expect(blockProp('relatedIssues')).toMatchObject([issue1, issue2]);
      });
    });

    it('shows an error message if the fetch fails', async () => {
      mockAxios.onGet(propsData.endpoint).replyOnce(HTTP_STATUS_SERVICE_UNAVAILABLE);
      createWrapper();
      await axios.waitForAll();

      expect(blockProp('relatedIssues')).toEqual([]);
      expect(createAlert).toHaveBeenCalledTimes(1);
    });
  });

  describe('add related issue', () => {
    beforeEach(async () => {
      mockAxios.onGet(propsData.endpoint).replyOnce(HTTP_STATUS_OK, []);
      createWrapper();
      await axios.waitForAll();
      blockEmit('show-form');
      await nextTick();
    });

    it('sets isSubmitting while the issues are added', async () => {
      mockAxios.onPost(propsData.endpoint).reply(HTTP_STATUS_OK, { issue: {} });
      blockEmit('add-issuable-form-submit', { pendingReferences: '#1' });
      await nextTick();

      expect(blockProp('isSubmitting')).toBe(true);

      await axios.waitForAll();

      expect(blockProp('isSubmitting')).toBe(false);
    });

    it('adds related issue with vulnerabilityLinkId populated', async () => {
      mockAxios
        .onPost(propsData.endpoint)
        .replyOnce(HTTP_STATUS_OK, { issue: {}, id: issue1.vulnerabilityLinkId });
      blockEmit('add-issuable-form-submit', { pendingReferences: '#1' });
      await axios.waitForAll();

      expect(mockAxios.history.post).toHaveLength(1);
      const requestData = JSON.parse(mockAxios.history.post[0].data);
      expect(requestData.target_issue_iid).toBe('1');
      expect(requestData.target_project_id).toBe(propsData.projectPath);
      expect(blockProp('relatedIssues')).toHaveLength(1);
      expect(blockProp('relatedIssues')[0].vulnerabilityLinkId).toBe(issue1.vulnerabilityLinkId);
      expect(createAlert).not.toHaveBeenCalled();
    });

    it('adds multiple issues', async () => {
      mockAxios.onPost(propsData.endpoint).reply(HTTP_STATUS_OK, { issue: {} });
      blockEmit('add-issuable-form-submit', { pendingReferences: '#1 #2 #3' });
      await axios.waitForAll();

      expect(mockAxios.history.post).toHaveLength(3);
      expect(blockProp('relatedIssues')).toHaveLength(3);
      expect(blockProp('isFormVisible')).toBe(false);
      expect(blockProp('inputValue')).toBe('');
    });

    it('adds only issues that returns issue', async () => {
      mockAxios
        .onPost(propsData.endpoint)
        .replyOnce(HTTP_STATUS_OK, { issue: {} })
        .onPost(propsData.endpoint)
        .replyOnce(HTTP_STATUS_SERVICE_UNAVAILABLE)
        .onPost(propsData.endpoint)
        .replyOnce(HTTP_STATUS_OK, { issue: {} })
        .onPost(propsData.endpoint)
        .replyOnce(HTTP_STATUS_SERVICE_UNAVAILABLE);
      blockEmit('add-issuable-form-submit', { pendingReferences: '#1 #2 #3 #4' });
      await axios.waitForAll();

      expect(mockAxios.history.post).toHaveLength(4);
      expect(blockProp('relatedIssues')).toHaveLength(2);
      expect(blockProp('isFormVisible')).toBe(true);
      expect(blockProp('inputValue')).toBe('');
      expect(blockProp('pendingReferences')).toEqual(['#2', '#4']);
    });
  });

  describe('related issues form', () => {
    it('resets form and hides it', async () => {
      createWrapper();
      blockEmit('show-form');
      blockEmit('add-issuable-form-input', {
        untouchedRawReferences: ['135', '246'],
        touchedReference: 'some input value',
      });
      await nextTick();

      expect(blockProp('isFormVisible')).toBe(true);
      expect(blockProp('inputValue')).toBe('some input value');
      expect(blockProp('pendingReferences')).toEqual(['135', '246']);

      blockEmit('add-issuable-form-cancel');
      await nextTick();

      expect(blockProp('isFormVisible')).toBe(false);
      expect(blockProp('inputValue')).toBe('');
      expect(blockProp('pendingReferences')).toEqual([]);
    });
  });

  describe('pending references', () => {
    it('adds pending references', async () => {
      const pendingReferences = ['135', '246'];
      const untouchedRawReferences = ['357', '468'];
      const touchedReference = 'touchedReference';
      createWrapper();
      blockEmit('add-issuable-form-blur', pendingReferences.join(' '));
      blockEmit('add-issuable-form-input', { untouchedRawReferences, touchedReference });
      await nextTick();

      expect(blockProp('pendingReferences')).toEqual(
        pendingReferences.concat(untouchedRawReferences),
      );
      expect(blockProp('inputValue')).toBe(touchedReference);
    });

    it('processes pending references', async () => {
      createWrapper();
      blockEmit('add-issuable-form-blur', '135 246');
      await nextTick();

      expect(blockProp('pendingReferences')).toEqual(['135', '246']);
      expect(blockProp('inputValue')).toBe('');
    });

    it('removes pending reference', async () => {
      createWrapper();
      blockEmit('add-issuable-form-blur', '135 246 357');
      blockEmit('pending-issuable-remove-request', 1);
      await nextTick();

      expect(blockProp('pendingReferences')).toEqual(['135', '357']);
    });
  });

  describe('remove related issue', () => {
    beforeEach(async () => {
      mockAxios.onGet(propsData.endpoint).replyOnce(HTTP_STATUS_OK, [issue1, issue2]);
      createWrapper();
      await axios.waitForAll();
    });

    it('removes related issue', async () => {
      mockAxios
        .onDelete(`${propsData.endpoint}/${issue1.vulnerabilityLinkId}`)
        .replyOnce(HTTP_STATUS_OK);
      blockEmit('related-issue-remove-request', issue1.id);
      await axios.waitForAll();

      expect(mockAxios.history.delete).toHaveLength(1);
      expect(blockProp('relatedIssues')).toMatchObject([issue2]);
    });

    it('shows error message if related issue could not be removed', async () => {
      mockAxios
        .onDelete(`${propsData.endpoint}/${issue1.vulnerabilityLinkId}`)
        .replyOnce(HTTP_STATUS_SERVICE_UNAVAILABLE);
      blockEmit('related-issue-remove-request', issue1.id);
      await axios.waitForAll();

      expect(mockAxios.history.delete).toHaveLength(1);
      expect(blockProp('relatedIssues')).toMatchObject([issue1, issue2]);
      expect(createAlert).toHaveBeenCalledTimes(1);
    });
  });

  describe('issues-count-change event', () => {
    it('emits the count once related issues are fetched', async () => {
      mockAxios.onGet(propsData.endpoint).replyOnce(HTTP_STATUS_OK, [issue1, issue2]);
      createWrapper();
      await axios.waitForAll();

      expect(wrapper.emitted('issues-count-change')).toEqual([[2]]);
    });

    describe('when a related issue is removed', () => {
      beforeEach(async () => {
        mockAxios.onGet(propsData.endpoint).replyOnce(HTTP_STATUS_OK, [issue1, issue2]);
        createWrapper();
        await axios.waitForAll();

        mockAxios
          .onDelete(`${propsData.endpoint}/${issue1.vulnerabilityLinkId}`)
          .replyOnce(HTTP_STATUS_OK);
        blockEmit('related-issue-remove-request', issue1.id);
        await axios.waitForAll();
      });

      it('emits the updated count', () => {
        expect(wrapper.emitted('issues-count-change')).toEqual([[2], [1]]);
      });
    });
  });

  describe('when linked issue is already created', () => {
    beforeEach(async () => {
      mockAxios
        .onGet(propsData.endpoint)
        .replyOnce(HTTP_STATUS_OK, [issue1, { ...issue2, vulnerability_link_type: 'created' }]);
      createWrapper({ stubs: { RelatedIssuesBlock } });
      await axios.waitForAll();
    });

    it('does not display the create issue button', () => {
      expect(findCreateIssueButton().exists()).toBe(false);
    });
  });

  describe('when linked issue is not yet created', () => {
    beforeEach(async () => {
      mockAxios.onGet(propsData.endpoint).replyOnce(HTTP_STATUS_OK, [issue1, issue2]);
      createWrapper({ stubs: { RelatedIssuesBlock } });
      await axios.waitForAll();
    });

    it('displays the create issue button', () => {
      expect(findCreateIssueButton().exists()).toBe(true);
    });

    it('calls new issue endpoint on click', () => {
      findCreateIssueButton().vm.$emit('click');
      expect(visitUrl).toHaveBeenCalledWith(newIssueUrl);
    });
  });

  describe('when project issue tracking is disabled', () => {
    it('hides the "Create Issue" button', () => {
      createWrapper({
        provide: {
          newIssueUrl: undefined,
        },
      });

      expect(findCreateIssueButton().exists()).toBe(false);
    });
  });
});
