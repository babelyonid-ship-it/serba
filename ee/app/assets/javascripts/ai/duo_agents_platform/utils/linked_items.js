import { isModifierKey } from '~/lib/utils/common_utils';

const LINK_TYPE_SOURCE = 'SOURCE';
const LINK_TYPE_CREATED = 'CREATED';
const LINK_TYPE_TRIGGERED = 'TRIGGERED';

const filterLinks = (links, artifact, linkType) =>
  links.filter((link) => link.linkType === linkType && link[artifact]);

export const getSourceLinks = ({
  workItemLinks = [],
  mergeRequestLinks = [],
  noteLinks = [],
  pipelineLinks = [],
  workflowLinks = [],
}) => ({
  workItemLinks: filterLinks(workItemLinks, 'workItem', LINK_TYPE_SOURCE),
  mergeRequestLinks: filterLinks(mergeRequestLinks, 'mergeRequest', LINK_TYPE_SOURCE),
  noteLinks: filterLinks(noteLinks, 'note', LINK_TYPE_TRIGGERED),
  pipelineLinks: filterLinks(pipelineLinks, 'pipeline', LINK_TYPE_SOURCE),
  workflowLinks: filterLinks(workflowLinks, 'linkedWorkflow', LINK_TYPE_SOURCE),
});

export const getCreatedLinks = ({
  workItemLinks = [],
  mergeRequestLinks = [],
  noteLinks = [],
  pipelineLinks = [],
}) => ({
  workItemLinks: filterLinks(workItemLinks, 'workItem', LINK_TYPE_CREATED),
  mergeRequestLinks: filterLinks(mergeRequestLinks, 'mergeRequest', LINK_TYPE_CREATED),
  noteLinks: filterLinks(noteLinks, 'note', LINK_TYPE_CREATED),
  pipelineLinks: filterLinks(pipelineLinks, 'pipeline', LINK_TYPE_CREATED),
});

export const hasLinkedItems = (props) =>
  [getSourceLinks(props), getCreatedLinks(props)].some((links) =>
    Object.values(links).some((filtered) => filtered.length),
  ) || Boolean(props.workItem || props.mergeRequest || props.flowTrigger);

export const openLinkedItemRoute = (event, item, router) => {
  if (!item.route || isModifierKey(event)) return;
  event.preventDefault();
  router.push(item.route);
};
