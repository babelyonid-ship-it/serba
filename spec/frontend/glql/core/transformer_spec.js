import { glql } from '@gitlab/query-language-rust';
import { transform } from '~/glql/core/transformer';

jest.mock('@gitlab/query-language-rust', () => ({
  glql: {
    transform: jest.fn(),
  },
}));

describe('transform', () => {
  const mockData = { project: { workItems: { nodes: [] } } };
  const mockFields = 'title, state';
  const mockMode = 'analytics';
  const mockSource = 'WorkItems';

  afterEach(() => {
    jest.resetAllMocks();
  });

  it('passes fields, mode, and source to glql.transform', async () => {
    glql.transform.mockResolvedValue({ success: true, data: { nodes: [] } });

    await transform(mockData, { fields: mockFields, mode: mockMode, source: mockSource });

    expect(glql.transform).toHaveBeenCalledWith(mockData, {
      fields: mockFields,
      mode: mockMode,
      source: mockSource,
    });
  });

  describe('when source is not provided', () => {
    beforeEach(async () => {
      glql.transform.mockResolvedValue({ success: true, data: { nodes: [] } });

      await transform(mockData, { fields: mockFields, mode: mockMode });
    });

    it('passes undefined source', () => {
      expect(glql.transform).toHaveBeenCalledWith(mockData, {
        fields: mockFields,
        mode: mockMode,
        source: undefined,
      });
    });
  });

  it('returns result.data on success', async () => {
    const expectedData = { nodes: [{ title: 'Issue 1' }], pageInfo: { hasNextPage: false } };
    glql.transform.mockResolvedValue({ success: true, data: expectedData });

    const result = await transform(mockData, {
      fields: mockFields,
      mode: mockMode,
      source: mockSource,
    });

    expect(result).toEqual(expectedData);
  });

  describe('when result is not successful', () => {
    beforeEach(() => {
      glql.transform.mockResolvedValue({ success: false, error: 'Transform failed' });
    });

    it('throws an error', async () => {
      await expect(
        transform(mockData, { fields: mockFields, mode: mockMode, source: mockSource }),
      ).rejects.toThrow('Transform failed');
    });
  });
});
