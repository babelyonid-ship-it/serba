# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::Storage::OrganizationPool, :saas, feature_category: :consumables_cost_management do
  let_it_be(:billed_organization) { create(:organization) }
  let_it_be_with_refind(:nominated_group) { create(:group, organization: billed_organization) }
  let_it_be_with_refind(:other_group) { create(:group, organization: billed_organization) }
  let_it_be_with_refind(:other_subgroup) { create(:group, parent: other_group) }

  before_all do
    create(:organization_gitlab_subscription, organization: billed_organization,
      gitlab_subscription: create(:gitlab_subscription, namespace: nominated_group))

    create(:project_statistics, project: create(:project, namespace: nominated_group), repository_size: 15.gigabytes)
    create(:project_statistics, project: create(:project, namespace: other_subgroup), repository_size: 30.gigabytes)

    create(:namespace_limit, namespace: nominated_group, additional_purchased_storage_size: 50.gigabytes / 1.megabyte)
    create(:namespace_limit, namespace: other_group, additional_purchased_storage_size: 1.gigabyte / 1.megabyte)
  end

  before do
    stub_ee_application_setting(repository_size_limit: 10.gigabytes)
    stub_feature_flags(organization_billing: billed_organization)
  end

  subject(:pool) { described_class.new(Group.find(other_subgroup.id)) }

  describe '#additional_purchased_storage_size' do
    it "sums every top-level group's purchased storage, in megabytes" do
      expect(pool.additional_purchased_storage_size).to eq(51.gigabytes / 1.megabyte)
    end
  end

  describe '#repository_size_excess', :use_clean_rails_memory_store_caching do
    it "sums the excess of every project in the Organization over the nominated group's limit" do
      expect(pool.repository_size_excess).to eq(25.gigabytes)
    end

    it 'reads past the cache with fresh: true' do
      pool.repository_size_excess
      create(:project_statistics, project: create(:project, namespace: other_group), repository_size: 12.gigabytes)

      expect(described_class.new(Group.find(other_group.id)).repository_size_excess).to eq(25.gigabytes)
      expect(described_class.new(Group.find(other_group.id)).repository_size_excess(fresh: true)).to eq(27.gigabytes)
    end
  end
end
