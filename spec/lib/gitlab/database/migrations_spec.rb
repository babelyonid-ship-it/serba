# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Database::Migrations, feature_category: :database do
  describe '.post_deployment?' do
    using RSpec::Parameterized::TableSyntax

    where(:path, :expected) do
      'db/post_migrate/20260101000000_example.rb'                     | true
      '/opt/gitlab/db/post_migrate/20260101000000_example.rb'         | true
      'ee/db/geo/post_migrate/20260101000000_example.rb'              | true
      Pathname.new('db/post_migrate/20260101000000_example.rb')       | true
      'db/migrate/20260101000000_example.rb'                          | false
      'ee/db/geo/migrate/20260101000000_example.rb'                   | false
      'db/migrate/20260101000000_add_db_post_migrate_column.rb'       | false
      nil                                                             | false
    end

    with_them do
      it { expect(described_class.post_deployment?(path)).to eq(expected) }
    end
  end
end
