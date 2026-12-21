import { GlBadge, GlButton, GlIcon, GlTable } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import PackageRulesTable from 'ee/dependency_firewall/components/package_rules_table.vue';
import PackageReasonCell from 'ee/security_orchestration/components/policy_drawer/dependency_firewall/package_reason_cell.vue';

const NEW_POLICY_PATH = '/groups/acme/-/security/policies/new?type=dependency_firewall_policy';

const items = [
  {
    id: 'r1:0',
    rule: 'deny',
    name: 'left-pad',
    version: '1.3.0',
    reason: 'CVE-2026-0001',
    referenceLink: 'https://example.com/advisories/left-pad',
    policyName: 'Deny known bad versions',
    source: { namespace: { fullPath: 'acme' } },
    sourceRelationship: 'DIRECT',
  },
  {
    id: 'r2:allowed:0',
    rule: 'allow',
    name: 'lodash',
    version: '4.17.20',
    reason: null,
    referenceLink: null,
    policyName: 'Parent baseline',
    source: { namespace: { fullPath: 'parent' } },
    sourceRelationship: 'INHERITED_ONLY',
  },
];

describe('PackageRulesTable', () => {
  let wrapper;

  const createComponent = ({ props = {}, namespaceType = 'group' } = {}) => {
    wrapper = mountExtended(PackageRulesTable, {
      provide: { namespaceType },
      propsData: { items, newPolicyPath: NEW_POLICY_PATH, ...props },
    });
  };

  const findRows = () => wrapper.findAll('tbody tr');
  const findEmptyState = () => wrapper.findByTestId('package-rules-empty-state');
  const findEmptyStateButton = () => findEmptyState().findComponent(GlButton);
  const findReasonCell = (rowIndex) => findRows().at(rowIndex).findComponent(PackageReasonCell);

  describe('with rows', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders one row per entry with its package, version, rule, policy and source', () => {
      const firstRow = findRows().at(0).text();

      expect(findRows()).toHaveLength(2);
      expect(firstRow).toContain('left-pad');
      expect(firstRow).toContain('1.3.0');
      expect(firstRow).toContain('Deny');
      expect(firstRow).toContain('Deny known bad versions');
      expect(firstRow).toContain('This group');
      expect(findRows().at(1).text()).toContain('parent');
    });

    it('shows a Deny or Allow badge in the Rule column', () => {
      const badgeAt = (index) => findRows().at(index).findComponent(GlBadge);

      expect(badgeAt(0).text()).toBe('Deny');
      expect(badgeAt(0).props('variant')).toBe('danger');
      expect(badgeAt(1).text()).toBe('Allow');
      expect(badgeAt(1).props('variant')).toBe('success');
    });

    it('marks the package name as the row header', () => {
      expect(findRows().at(0).find('th').text()).toBe('left-pad');
    });

    it('has a screen reader only caption', () => {
      expect(wrapper.find('caption').text()).toBe('Package rules');
      expect(wrapper.find('table').classes()).toContain('[&>caption]:gl-sr-only');
    });

    it.each`
      rowIndex | name          | version      | reason             | referenceLink
      ${0}     | ${'left-pad'} | ${'1.3.0'}   | ${'CVE-2026-0001'} | ${'https://example.com/advisories/left-pad'}
      ${1}     | ${'lodash'}   | ${'4.17.20'} | ${null}            | ${null}
    `(
      'passes the $name entry to the shared reason cell',
      ({ rowIndex, name, version, reason, referenceLink }) => {
        expect(findReasonCell(rowIndex).props()).toEqual({ name, version, reason, referenceLink });
      },
    );

    describe('for an entry without a reason', () => {
      it('shows None', () => {
        expect(findRows().at(1).text()).toContain('None');
      });
    });
  });

  describe('in a project', () => {
    beforeEach(() => {
      createComponent({ namespaceType: 'project' });
    });

    it('labels entries defined here as This project', () => {
      expect(findRows().at(0).text()).toContain('This project');
    });
  });

  describe('while loading', () => {
    beforeEach(() => {
      createComponent({ props: { items: [], loading: true } });
    });

    it('marks the table busy instead of showing the empty state', () => {
      expect(wrapper.findComponent(GlTable).attributes('aria-busy')).toBe('true');
      expect(findEmptyState().exists()).toBe(false);
    });
  });

  describe('without entries', () => {
    describe('when the user can edit policies', () => {
      beforeEach(() => {
        createComponent({ props: { items: [], canEditPolicies: true } });
      });

      it('shows a shield icon and the empty state title instead of the table', () => {
        expect(findEmptyState().findComponent(GlIcon).props('name')).toBe('shield');
        expect(findEmptyState().find('h2').text()).toBe('No package rules yet');
        expect(wrapper.findComponent(GlTable).exists()).toBe(false);
      });

      it('explains how to add package rules', () => {
        expect(findEmptyState().find('p').text()).toBe(
          'Deny or allow package versions for the projects a policy covers. Add entries in a policy; each change is a merge request.',
        );
      });

      it('offers a new policy', () => {
        expect(findEmptyStateButton().text()).toBe('New policy');
        expect(findEmptyStateButton().props('variant')).toBe('confirm');
        expect(findEmptyStateButton().attributes('href')).toBe(NEW_POLICY_PATH);
      });
    });

    describe('when the user cannot edit policies', () => {
      beforeEach(() => {
        createComponent({ props: { items: [], canEditPolicies: false } });
      });

      it('explains who can add package rules and offers no action', () => {
        expect(findEmptyState().find('p').text()).toBe(
          'Package rules deny or allow package versions for the projects a policy covers. Only users who can manage security policies can add them.',
        );
        expect(findEmptyStateButton().exists()).toBe(false);
      });
    });
  });
});
