import { GlAlert, GlLink, GlTableLite } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import DbBatchedBackgroundMigrationsSection from '~/admin/database_diagnostics/components/db_batched_background_migrations_section.vue';
import {
  batchedBackgroundMigrations,
  batchedBackgroundMigrationsEmpty,
  batchedBackgroundMigrationsNotChecked,
} from '../mock_data';

const PREFIX = 'batched-background-migrations';

const buildMigrations = (count) =>
  Array.from({ length: count }, (_, index) => ({
    id: index + 1,
    job_class_name: `BackfillThing${index + 1}`,
    table_name: 'issues',
    column_name: 'id',
    status: 'active',
  }));

describe('DbBatchedBackgroundMigrationsSection component', () => {
  let wrapper;

  const findStatusIcon = () => wrapper.findComponentByTestId(`${PREFIX}-status-icon`);
  const findCountBadge = () => wrapper.findByTestId(`${PREFIX}-count`);
  const findEmpty = () => wrapper.findByTestId(`${PREFIX}-empty`);
  const findTable = () => wrapper.findComponentByTestId(`${PREFIX}-table`);
  const findCapped = () => wrapper.findByTestId(`${PREFIX}-capped`);
  const findStatusBadge = (status) => wrapper.findComponentByTestId(`${PREFIX}-status-${status}`);
  const findAllAlerts = () => wrapper.findAllComponents(GlAlert);
  const findDocsLink = () => wrapper.findComponent(GlLink);

  const createComponent = ({ props = {} } = {}) => {
    wrapper = mountExtended(DbBatchedBackgroundMigrationsSection, {
      propsData: {
        batchedBackgroundMigrations: batchedBackgroundMigrationsEmpty,
        dbName: 'main',
        ...props,
      },
    });
  };

  describe('when no migration failed or is unfinished', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders a green status icon and no count badge', () => {
      expect(findStatusIcon().props('variant')).toBe('success');
      expect(findStatusIcon().props('name')).toBe('check-circle-filled');
      expect(findCountBadge().exists()).toBe(false);
    });

    it('renders the all-clear line instead of the table', () => {
      expect(findEmpty().text()).toBe('All batched background migrations have finished.');
      expect(wrapper.findComponent(GlTableLite).exists()).toBe(false);
      expect(findAllAlerts()).toHaveLength(0);
    });

    it('links to the documentation', () => {
      expect(findDocsLink().attributes('href')).toBe(
        '/help/administration/postgresql/diagnostics#batched-background-migrations-check',
      );
    });
  });

  describe('when migrations failed or are unfinished', () => {
    beforeEach(() => {
      createComponent({ props: { batchedBackgroundMigrations } });
    });

    it('renders the worst severity as the status icon and counts the findings', () => {
      expect(findStatusIcon().props('variant')).toBe('danger');
      expect(findStatusIcon().props('name')).toBe('error');
      expect(findCountBadge().text()).toBe('2');
    });

    it('renders an alert for each finding', () => {
      expect(findAllAlerts().wrappers.map((alert) => alert.props('variant'))).toEqual([
        'danger',
        'warning',
      ]);
      expect(
        wrapper.findByTestId(`${PREFIX}-finding-batched_background_migrations_failed`).exists(),
      ).toBe(true);
      expect(
        wrapper.findByTestId(`${PREFIX}-finding-batched_background_migrations_unfinished`).exists(),
      ).toBe(true);
    });

    it('renders the migrations in the order the check supplied', () => {
      expect(findTable().props('items')).toEqual(batchedBackgroundMigrations.migrations);
      expect(findEmpty().exists()).toBe(false);
    });

    it('renders the ID the Rake task takes', () => {
      const firstRow = findTable().find('tbody tr');

      expect(firstRow.find('code').text()).toBe('main_7');
    });

    it('links the ID to the page of the migration on its database', () => {
      const firstRow = findTable().find('tbody tr');

      expect(firstRow.findComponent(GlLink).attributes('href')).toBe(
        '/admin/background_migrations/7?database=main',
      );
    });

    it('marks a failed migration as an error', () => {
      expect(findStatusBadge('failed').props('variant')).toBe('danger');
      expect(findStatusBadge('failed').text()).toBe('Failed');
    });

    it.each([
      ['paused', 'Paused'],
      ['active', 'Active'],
      ['finalizing', 'Finalizing'],
    ])('marks a %s migration as a warning', (status, label) => {
      expect(findStatusBadge(status).props('variant')).toBe('warning');
      expect(findStatusBadge(status).text()).toBe(label);
    });

    it('does not say the list was cut', () => {
      expect(findCapped().exists()).toBe(false);
    });
  });

  describe('when a finding has no migration to list', () => {
    beforeEach(() => {
      createComponent({
        props: { batchedBackgroundMigrations: batchedBackgroundMigrationsNotChecked },
      });
    });

    it('renders the finding without the all-clear line or the table', () => {
      expect(findStatusIcon().props('variant')).toBe('warning');
      expect(
        wrapper
          .findByTestId(`${PREFIX}-finding-batched_background_migrations_not_checked`)
          .exists(),
      ).toBe(true);
      expect(findEmpty().exists()).toBe(false);
      expect(wrapper.findComponent(GlTableLite).exists()).toBe(false);
    });
  });

  describe('when a migration has an unknown status', () => {
    beforeEach(() => {
      createComponent({
        props: {
          batchedBackgroundMigrations: {
            ...batchedBackgroundMigrations,
            migrations: [{ ...batchedBackgroundMigrations.migrations[0], status: 'mystery' }],
          },
        },
      });
    });

    it('renders a warning badge with the raw status', () => {
      expect(findStatusBadge('mystery').props('variant')).toBe('warning');
      expect(findStatusBadge('mystery').text()).toBe('mystery');
    });
  });

  describe('when the check cut the list', () => {
    beforeEach(() => {
      createComponent({
        props: {
          batchedBackgroundMigrations: { ...batchedBackgroundMigrations, migrations_capped: true },
        },
      });
    });

    it('says so with the number of rows shown', () => {
      expect(findCapped().text()).toBe(
        'Only the first 4 migrations are listed. The findings above count every migration.',
      );
    });
  });

  describe('with exactly 50 rows', () => {
    const migrations = buildMigrations(50);

    describe('and the check did not cut the list', () => {
      beforeEach(() => {
        createComponent({
          props: {
            batchedBackgroundMigrations: { ...batchedBackgroundMigrations, migrations },
          },
        });
      });

      it('lists every row without a note', () => {
        expect(findTable().props('items')).toHaveLength(50);
        expect(findCapped().exists()).toBe(false);
      });
    });

    describe('and the check cut the list', () => {
      beforeEach(() => {
        createComponent({
          props: {
            batchedBackgroundMigrations: {
              ...batchedBackgroundMigrations,
              migrations,
              migrations_capped: true,
            },
          },
        });
      });

      it('lists every row with a note', () => {
        expect(findTable().props('items')).toHaveLength(50);
        expect(findCapped().text()).toBe(
          'Only the first 50 migrations are listed. The findings above count every migration.',
        );
      });
    });
  });
});
