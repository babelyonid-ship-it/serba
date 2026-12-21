import {
  batchedBackgroundMigrations,
  batchedBackgroundMigrationsEmpty,
  batchedBackgroundMigrationsNotChecked,
} from 'jest/admin/database_diagnostics/mock_data';
import DbBatchedBackgroundMigrationsSection from './db_batched_background_migrations_section.vue';

export default {
  title: 'admin/database_diagnostics/components/db_batched_background_migrations_section',
  component: DbBatchedBackgroundMigrationsSection,
  parameters: {
    docs: {
      description: {
        component:
          'Lists the batched background migrations that failed or are not finished on a database. Details start collapsed, so use the Details toggle to reveal the table.',
      },
    },
  },
  argTypes: {
    batchedBackgroundMigrations: { control: false },
  },
};

const Template = (args, { argTypes }) => ({
  props: Object.keys(argTypes),
  components: { DbBatchedBackgroundMigrationsSection },
  template: '<db-batched-background-migrations-section v-bind="$props" />',
});

// A failed migration (error) and paused, active and finalizing migrations (warning).
export const Default = Template.bind({});
Default.args = { batchedBackgroundMigrations, dbName: 'main' };

export const Empty = Template.bind({});
Empty.args = { batchedBackgroundMigrations: batchedBackgroundMigrationsEmpty, dbName: 'main' };

// The database should hold the table but does not, so the check does not report a clean result.
export const NotChecked = Template.bind({});
NotChecked.args = {
  batchedBackgroundMigrations: batchedBackgroundMigrationsNotChecked,
  dbName: 'main',
};
