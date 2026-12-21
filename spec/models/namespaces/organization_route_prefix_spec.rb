# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::OrganizationRoutePrefix, feature_category: :organization do
  # rubocop:disable Gitlab/RSpec/AvoidCreateDefaultOrganization -- the default organization never scopes paths
  let_it_be(:default_organization) { create(:organization, :default) }
  # rubocop:enable Gitlab/RSpec/AvoidCreateDefaultOrganization

  let_it_be(:organization) { create(:organization, path: 'acme') }

  before do
    stub_feature_flags(organization_scoped_route_paths: organization)
  end

  describe '.for_organization' do
    it 'returns the prefix for a non-default organization' do
      expect(described_class.for_organization(organization)).to eq('o/acme')
    end

    it 'returns nil for the default organization, without the flag and without an organization',
      :aggregate_failures do
      stub_feature_flags(organization_scoped_route_paths: true)

      expect(described_class.for_organization(default_organization)).to be_nil
      expect(described_class.for_organization(nil)).to be_nil

      stub_feature_flags(organization_scoped_route_paths: false)

      expect(described_class.for_organization(organization)).to be_nil
    end
  end

  describe 'a new top-level group' do
    it 'stores the prefix in a non-default organization', :aggregate_failures do
      group = create(:group, path: 'foo', organization: organization)

      expect(group.route.path).to eq('o/acme/foo')
      expect(group.full_path).to eq('o/acme/foo')
      expect(Group.find_by_full_path('o/acme/foo')).to eq(group)
    end

    it 'stores a bare path in the default organization' do
      stub_feature_flags(organization_scoped_route_paths: true)

      group = create(:group, path: 'foo', organization: default_organization)

      expect(group.route.path).to eq('foo')
    end

    it 'stores a bare path when the flag is off for the organization' do
      stub_feature_flags(organization_scoped_route_paths: false)

      group = create(:group, path: 'foo', organization: organization)

      expect(group.route.path).to eq('foo')
    end

    # Only while Cells is disabled. With Cells enabled both rows claim the bare `foo`, because
    # `Route` claims the path without its prefix, so the second create fails the claim.
    it 'may share its path with a bare group elsewhere while Cells is disabled', :aggregate_failures do
      create(:group, path: 'foo', organization: default_organization)

      group = create(:group, path: 'foo', organization: organization)

      expect(group).to be_persisted
      expect(group.route.path).to eq('o/acme/foo')
    end

    it 'rejects a reserved name after the prefix', :aggregate_failures do
      group = build(:group, path: 'admin', organization: organization)

      expect(group.build_full_path).to eq('o/acme/admin')
      expect(group).not_to be_valid
      expect(group.errors[:path]).to include(a_string_matching(/reserved/))
    end
  end

  describe 'children of a prefixed group' do
    let(:prefixed_group) { create(:group, path: 'foo', organization: organization) }

    it 'inherit the prefix through the parent path', :aggregate_failures do
      subgroup = create(:group, path: 'sub', parent: prefixed_group)
      project = create(:project, path: 'bar', namespace: prefixed_group)

      expect(subgroup.route.path).to eq('o/acme/foo/sub')
      expect(project.route.path).to eq('o/acme/foo/bar')
      expect(project.full_path).to eq('o/acme/foo/bar')
    end
  end

  describe 'the stored route as the marker' do
    it 'keeps the prefix on rename, also with the flag off, and leaves a redirect route', :aggregate_failures do
      group = create(:group, path: 'foo', organization: organization)
      stub_feature_flags(organization_scoped_route_paths: false)

      group.update!(path: 'renamed')

      expect(group.route.path).to eq('o/acme/renamed')
      expect(group.redirect_routes.pluck(:path)).to contain_exactly('o/acme/foo')
    end

    it 'keeps an existing bare root bare on rename' do
      group = create(:group, path: 'legacy', organization: default_organization)
      group.update_column(:organization_id, organization.id)

      group.reload.update!(path: 'legacy-renamed')

      expect(group.route.path).to eq('legacy-renamed')
    end

    it 'does not touch the route when only the organization changes' do
      group = create(:group, path: 'legacy', organization: default_organization)

      group.update!(organization: organization)

      expect(group.route.path).to eq('legacy')
    end

    it 'decides afresh for a subgroup promoted to root' do
      parent = create(:group, path: 'legacy', organization: default_organization)
      subgroup = create(:group, path: 'sub', parent: parent)
      subgroup.update_column(:organization_id, organization.id)

      subgroup.reload.update!(parent: nil)

      expect(subgroup.route.path).to eq('o/acme/sub')
    end

    it 'drops the prefix when a prefixed root moves under a bare parent' do
      stub_feature_flags(organization_scoped_route_paths: false)
      parent = create(:group, path: 'legacy', organization: organization)
      stub_feature_flags(organization_scoped_route_paths: organization)
      group = create(:group, path: 'foo', organization: organization)

      group.update!(parent: parent)

      expect(group.route.path).to eq('legacy/foo')
    end
  end
end
