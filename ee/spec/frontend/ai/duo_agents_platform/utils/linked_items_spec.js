import {
  getCreatedLinks,
  getSourceLinks,
  hasLinkedItems,
  openLinkedItemRoute,
} from 'ee/ai/duo_agents_platform/utils/linked_items';

describe('linked items utils', () => {
  const workItem = { id: 'gid://gitlab/WorkItem/1' };
  const mergeRequest = { id: 'gid://gitlab/MergeRequest/1' };
  const note = { id: 'gid://gitlab/Note/1' };
  const pipeline = { id: 'gid://gitlab/Ci::Pipeline/1' };
  const linkedWorkflow = { id: 'gid://gitlab/Ai::DuoWorkflows::Workflow/2' };

  const links = {
    workItemLinks: [
      { linkType: 'SOURCE', workItem },
      { linkType: 'CREATED', workItem },
      { linkType: 'SOURCE', workItem: null },
    ],
    mergeRequestLinks: [{ linkType: 'CREATED', mergeRequest }],
    noteLinks: [
      { linkType: 'TRIGGERED', note },
      { linkType: 'SOURCE', note },
    ],
    pipelineLinks: [{ linkType: 'SOURCE', pipeline }],
    workflowLinks: [
      { linkType: 'SOURCE', linkedWorkflow },
      { linkType: 'CREATED', linkedWorkflow },
    ],
  };

  describe('getSourceLinks', () => {
    it('keeps the source links that have a readable item', () => {
      expect(getSourceLinks(links)).toEqual({
        workItemLinks: [{ linkType: 'SOURCE', workItem }],
        mergeRequestLinks: [],
        noteLinks: [{ linkType: 'TRIGGERED', note }],
        pipelineLinks: [{ linkType: 'SOURCE', pipeline }],
        workflowLinks: [{ linkType: 'SOURCE', linkedWorkflow }],
      });
    });
  });

  describe('getCreatedLinks', () => {
    it('keeps the created links, without linked sessions', () => {
      expect(getCreatedLinks(links)).toEqual({
        workItemLinks: [{ linkType: 'CREATED', workItem }],
        mergeRequestLinks: [{ linkType: 'CREATED', mergeRequest }],
        noteLinks: [],
        pipelineLinks: [],
      });
    });
  });

  describe('hasLinkedItems', () => {
    it.each`
      description                             | props                                                             | expected
      ${'no links'}                           | ${{}}                                                             | ${false}
      ${'only links without a readable item'} | ${{ workItemLinks: [{ linkType: 'SOURCE', workItem: null }] }}    | ${false}
      ${'only a created linked session'}      | ${{ workflowLinks: [{ linkType: 'CREATED', linkedWorkflow }] }}   | ${false}
      ${'a source link'}                      | ${{ pipelineLinks: [{ linkType: 'SOURCE', pipeline }] }}          | ${true}
      ${'a created link'}                     | ${{ mergeRequestLinks: [{ linkType: 'CREATED', mergeRequest }] }} | ${true}
      ${'a legacy work item'}                 | ${{ workItem }}                                                   | ${true}
      ${'a legacy merge request'}             | ${{ mergeRequest }}                                               | ${true}
      ${'a flow trigger'}                     | ${{ flowTrigger: { id: 'gid://gitlab/Ai::FlowTrigger/1' } }}      | ${true}
    `('returns $expected with $description', ({ props, expected }) => {
      expect(hasLinkedItems(props)).toBe(expected);
    });
  });

  describe('openLinkedItemRoute', () => {
    const route = { name: 'show', params: { id: '2' } };
    let router;

    const createEvent = (modifiers = {}) => ({
      metaKey: false,
      ctrlKey: false,
      shiftKey: false,
      altKey: false,
      preventDefault: jest.fn(),
      ...modifiers,
    });

    beforeEach(() => {
      router = { push: jest.fn() };
    });

    it('opens the route of the item in the app', () => {
      const event = createEvent();

      openLinkedItemRoute(event, { route }, router);

      expect(event.preventDefault).toHaveBeenCalled();
      expect(router.push).toHaveBeenCalledWith(route);
    });

    it('follows the link of an item without a route', () => {
      const event = createEvent();

      openLinkedItemRoute(event, { href: '/items/1' }, router);

      expect(event.preventDefault).not.toHaveBeenCalled();
      expect(router.push).not.toHaveBeenCalled();
    });

    describe.each(['metaKey', 'ctrlKey', 'shiftKey', 'altKey'])('with %s held', (modifier) => {
      it('follows the link', () => {
        const event = createEvent({ [modifier]: true });

        openLinkedItemRoute(event, { route }, router);

        expect(event.preventDefault).not.toHaveBeenCalled();
        expect(router.push).not.toHaveBeenCalled();
      });
    });
  });
});
