import { parsePolicies } from 'ee/approvals/components/security_orchestration/utils';

const fullPath = 'group/project';

const rawPolicy = {
  yaml: `
    name: test policy
    enabled: true
    rules: []
    actions: []
    approval_settings:
      prevent_approval_by_author: true
  `,
  actionApprovers: [],
  editPath: '/edit',
  source: null,
};

describe('parsePolicies', () => {
  it('parses raw policies with fromYaml and attaches metadata', () => {
    const result = parsePolicies([rawPolicy], fullPath);

    expect(result).toHaveLength(1);
    expect(result[0]).toMatchObject({
      name: 'test policy',
      enabled: true,
      actionApprovers: [],
      editPath: '/edit',
      source: { project: { fullPath } },
    });
  });

  describe('when rawPolicy.source is null', () => {
    let result;

    beforeEach(() => {
      result = parsePolicies([rawPolicy], fullPath);
    });

    it('falls back to fullPath source', () => {
      expect(result[0].source).toEqual({ project: { fullPath } });
    });
  });

  describe('when rawPolicy.source is present', () => {
    let result;

    beforeEach(() => {
      const policyWithSource = { ...rawPolicy, source: { project: { fullPath: 'other/path' } } };
      result = parsePolicies([policyWithSource], fullPath);
    });

    it('uses rawPolicy.source', () => {
      expect(result[0].source).toEqual({ project: { fullPath: 'other/path' } });
    });
  });

  it('filters out policies that produce no name after parsing', () => {
    const noNamePolicy = { ...rawPolicy, yaml: 'enabled: true' };
    const result = parsePolicies([noNamePolicy], fullPath);

    expect(result).toHaveLength(0);
  });

  describe('when given empty input', () => {
    it('returns empty array', () => {
      expect(parsePolicies([], fullPath)).toEqual([]);
    });
  });
});
