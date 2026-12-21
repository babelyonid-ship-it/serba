// AI Catalog items, as the flow picker gets them: the ones the project has enabled.
export const mockCatalogFlows = [
  { id: 414, name: 'Developer flow', foundationalFlowReference: 'developer/v1' },
  { id: 415, name: 'Workplan flow', foundationalFlowReference: 'workplan/v1' },
  { id: 416, name: 'Custom flow', foundationalFlowReference: null },
];

export const validationMessage = (path, message, code = 'invalid_flow') => ({
  path,
  code,
  message,
  __typename: 'DapFactoryValidationMessage',
});
