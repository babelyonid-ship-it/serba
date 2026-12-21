import { GlAccordionItem, GlTableLite } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import PackageVersionViewList from 'ee/security_orchestration/components/policy_drawer/dependency_firewall/package_version_view_list.vue';
import PackageReasonCell from 'ee/security_orchestration/components/policy_drawer/dependency_firewall/package_reason_cell.vue';

describe('PackageVersionViewList', () => {
  let wrapper;

  const items = [
    {
      name: 'lodash',
      version: '4.17.20',
      reason: 'Known CVE',
      referenceLink: 'https://example.com/advisory',
    },
    { name: 'left-pad', version: '>=1.0.0 <2.0.0' },
    { name: 'react', version: '1.*' },
  ];

  const createComponent = ({ propsData = {} } = {}) => {
    wrapper = mountExtended(PackageVersionViewList, {
      propsData: { items, ...propsData },
    });
  };

  const findAccordionItem = () => wrapper.findComponent(GlAccordionItem);
  const findDescription = () =>
    findAccordionItem().find('[data-testid="accordion-table-list-description"]');
  const findRows = () => wrapper.findComponent(GlTableLite).find('tbody').findAll('tr');
  const findHeaders = () => wrapper.findComponent(GlTableLite).find('thead').findAll('th');
  const findCells = (rowIndex) => findRows().at(rowIndex).findAll('th, td');
  const findReasonCell = (rowIndex) => findCells(rowIndex).at(2).findComponent(PackageReasonCell);

  describe('when the list is denied', () => {
    beforeEach(() => {
      createComponent({ propsData: { isDenied: true } });
    });

    it('renders the denied title', () => {
      expect(findAccordionItem().props('title')).toBe('Denied package versions');
    });

    it('describes what happens to a denied version', () => {
      expect(findDescription().text()).toBe(
        'A denied version is blocked, or allowed with a warning when the enforcement type is Advisory.',
      );
    });
  });

  describe('when the list is allowed', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the allowed title', () => {
      expect(findAccordionItem().props('title')).toBe('Allowed package versions');
    });

    it('describes which rules an allowed version skips', () => {
      expect(findDescription().text()).toBe(
        'An allowed version skips the other rules in this policy, in other policies at the same level, and in policies below it. Rules set at a higher level still apply, and a Deny entry in any policy still applies. An allow in an Advisory policy never lifts a block from an Enforced policy.',
      );
    });
  });

  describe('table', () => {
    beforeEach(() => {
      createComponent({ propsData: { isDenied: true } });
    });

    it('marks the package name cell as the row header', () => {
      expect(findCells(0).at(0).element.tagName).toBe('TH');
      expect(findCells(0).at(0).attributes('scope')).toBe('row');
    });

    it('renders the column headers', () => {
      expect(findHeaders().wrappers.map((header) => header.text())).toEqual([
        'Package name',
        'Package version',
        'Reason',
      ]);
    });

    it('renders one row per entry', () => {
      expect(findRows()).toHaveLength(3);
    });

    it.each`
      rowIndex | name          | version
      ${0}     | ${'lodash'}   | ${'4.17.20'}
      ${1}     | ${'left-pad'} | ${'>=1.0.0 <2.0.0'}
      ${2}     | ${'react'}    | ${'1.*'}
    `('renders $name and version $version verbatim', ({ rowIndex, name, version }) => {
      const cells = findCells(rowIndex);

      expect(cells.at(0).text()).toBe(name);
      expect(cells.at(1).text()).toBe(version);
    });

    it('lets long package names and versions wrap inside the drawer', () => {
      const cells = findCells(0);

      expect(cells.at(0).find('span').classes()).toContain('gl-wrap-anywhere');
      expect(cells.at(1).find('span').classes()).toContain('gl-wrap-anywhere');
    });

    it.each`
      rowIndex | name          | version             | reason         | referenceLink
      ${0}     | ${'lodash'}   | ${'4.17.20'}        | ${'Known CVE'} | ${'https://example.com/advisory'}
      ${1}     | ${'left-pad'} | ${'>=1.0.0 <2.0.0'} | ${''}          | ${''}
      ${2}     | ${'react'}    | ${'1.*'}            | ${''}          | ${''}
    `(
      'passes the $name entry to the shared reason cell',
      ({ rowIndex, name, version, reason, referenceLink }) => {
        expect(findReasonCell(rowIndex).props()).toEqual({ name, version, reason, referenceLink });
      },
    );
  });

  describe('when the entry has a reason', () => {
    beforeEach(() => {
      createComponent({ propsData: { items: [items[0]] } });
    });

    it('renders the reason', () => {
      expect(findCells(0).at(2).text()).toBe('Known CVE');
    });
  });

  describe('when the entry has no reason', () => {
    beforeEach(() => {
      createComponent({ propsData: { items: [items[1]] } });
    });

    it('renders None', () => {
      expect(findCells(0).at(2).text()).toBe('None');
    });
  });
});
