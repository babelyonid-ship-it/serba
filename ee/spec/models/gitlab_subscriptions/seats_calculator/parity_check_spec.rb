# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSubscriptions::SeatsCalculator::ParityCheck, :click_house, :saas,
  feature_category: :seat_cost_management do
  let_it_be_with_refind(:root_namespace) { create(:group) }
  let_it_be(:owner) { create(:user) }
  let_it_be(:guest) { create(:user) }
  let_it_be(:user) { create(:user) }

  before_all do
    create(:gitlab_subscription, :ultimate, namespace: root_namespace)
    root_namespace.add_owner(owner)
    root_namespace.add_guest(guest)
  end

  before do
    insert_users_to_click_house(User.all)
    insert_members_to_click_house(Member.all)
  end

  def reload_namespace_traversal_paths_dict
    ClickHouse::Client.execute('SYSTEM RELOAD DICTIONARY namespace_traversal_paths_dict',
      click_house_admin_database)
  end

  shared_context 'with an invited group in the namespace traversal paths' do
    let_it_be(:invited_group) { create(:group) }

    before do
      insert_namespace_traversal_paths_to_click_house([invited_group])
      reload_namespace_traversal_paths_dict
    end

    after do
      ClickHouse::Client.execute('TRUNCATE TABLE namespace_traversal_paths', :main)
      reload_namespace_traversal_paths_dict
    end
  end

  describe '#result' do
    subject(:result) { described_class.new(root_namespace, billed_user_ids: root_namespace.billed_user_ids).result }

    it 'reports the namespace being checked' do
      expect(result).to include(
        Labkit::Fields::GL_ROOT_NAMESPACE_ID => root_namespace.id,
        namespace_type: 'Group',
        plan_name: 'ultimate',
        Labkit::Fields::GL_ORGANIZATION_ID => root_namespace.organization_id
      )
    end

    it 'reports matching totals' do
      expect(result).to include(
        production_billable_total: 1,
        click_house_billable_total: 1,
        billable_total_difference: 0
      )
    end

    it 'reports a total difference when ClickHouse is missing a billable user' do
      root_namespace.add_developer(user)

      expect(result).to include(
        production_billable_total: 2,
        click_house_billable_total: 1,
        billable_total_difference: -1
      )
    end

    it 'queries ClickHouse once per membership type' do
      expect(::ClickHouse::Client).to receive(:select).exactly(3).times.and_call_original

      result
    end

    it 'reports the error when the check fails', :aggregate_failures do
      error = ClickHouse::Client::DatabaseError.new('connection refused')
      allow(::ClickHouse::Client).to receive(:select).and_raise(error)

      expect(Gitlab::ErrorTracking).to receive(:track_exception)
        .with(error, Labkit::Fields::GL_ROOT_NAMESPACE_ID => root_namespace.id)
      expect(result).to eq(
        Labkit::Fields::GL_ROOT_NAMESPACE_ID => root_namespace.id,
        namespace_type: 'Group',
        plan_name: 'ultimate',
        Labkit::Fields::GL_ORGANIZATION_ID => root_namespace.organization_id,
        production_billable_total: 1,
        Labkit::Fields::ERROR_TYPE => 'ClickHouse::Client::DatabaseError'
      )
    end

    it 'does not report direct memberships when they match' do
      expect(result).not_to have_key(:direct_memberships)
    end

    it 'reports direct members missing from ClickHouse' do
      root_namespace.add_developer(user)

      expect(result).to include(
        direct_memberships: {
          missing_from_click_house_count: 1,
          extra_in_click_house_count: 0,
          missing_from_click_house_user_ids: [user.id],
          extra_in_click_house_user_ids: []
        }
      )
    end

    it 'caps direct membership samples at the sample size', :aggregate_failures do
      stub_const("#{described_class}::SAMPLE_SIZE", 2)
      users = create_list(:user, 3)
      root_namespace.add_members(users, :developer)

      direct_memberships = result[:direct_memberships]

      expect(direct_memberships[:missing_from_click_house_count]).to eq(3)
      expect(direct_memberships[:missing_from_click_house_user_ids].size).to eq(2)
      expect(direct_memberships[:missing_from_click_house_user_ids]).to all(be_in(users.map(&:id)))
    end

    it 'reports direct members in ClickHouse that production does not bill' do
      member = root_namespace.add_developer(user)
      insert_members_to_click_house([member])
      member.destroy!

      expect(result).to include(
        direct_memberships: {
          missing_from_click_house_count: 0,
          extra_in_click_house_count: 1,
          missing_from_click_house_user_ids: [],
          extra_in_click_house_user_ids: [user.id]
        }
      )
    end

    context 'with a group invited to a project' do
      include_context 'with an invited group in the namespace traversal paths'

      let_it_be(:project) { create(:project, namespace: root_namespace) }

      it 'does not report project group links when they match', :aggregate_failures do
        member = invited_group.add_developer(user)
        link = create(:project_group_link, project: project, group: invited_group)
        insert_members_to_click_house([member])
        insert_project_group_links_to_click_house([link])

        expect(result).to include(production_billable_total: 2, click_house_billable_total: 2)
        expect(result).not_to have_key(:project_group_links)
      end

      it 'reports invited members missing from ClickHouse' do
        invited_group.add_developer(user)
        link = create(:project_group_link, project: project, group: invited_group)
        insert_project_group_links_to_click_house([link])

        expect(result).to include(
          project_group_links: {
            missing_from_click_house_count: 1,
            extra_in_click_house_count: 0,
            missing_from_click_house_user_ids: [user.id],
            extra_in_click_house_user_ids: []
          }
        )
      end

      it 'reports invited members in ClickHouse that production does not bill' do
        member = invited_group.add_developer(user)
        link = create(:project_group_link, project: project, group: invited_group)
        insert_members_to_click_house([member])
        insert_project_group_links_to_click_house([link])
        link.destroy!

        expect(result).to include(
          project_group_links: {
            missing_from_click_house_count: 0,
            extra_in_click_house_count: 1,
            missing_from_click_house_user_ids: [],
            extra_in_click_house_user_ids: [user.id]
          }
        )
      end
    end

    context 'with a group invited to a group' do
      include_context 'with an invited group in the namespace traversal paths'

      it 'does not report group group links when they match', :aggregate_failures do
        member = invited_group.add_developer(user)
        link = create(:group_group_link, shared_group: root_namespace, shared_with_group: invited_group)
        insert_members_to_click_house([member])
        insert_group_group_links_to_click_house([link])

        expect(result).to include(production_billable_total: 2, click_house_billable_total: 2)
        expect(result).not_to have_key(:group_group_links)
      end

      it 'reports invited members missing from ClickHouse' do
        invited_group.add_developer(user)
        link = create(:group_group_link, shared_group: root_namespace, shared_with_group: invited_group)
        insert_group_group_links_to_click_house([link])

        expect(result).to include(
          group_group_links: {
            missing_from_click_house_count: 1,
            extra_in_click_house_count: 0,
            missing_from_click_house_user_ids: [user.id],
            extra_in_click_house_user_ids: []
          }
        )
      end

      it 'reports invited members in ClickHouse that production does not bill' do
        member = invited_group.add_developer(user)
        link = create(:group_group_link, shared_group: root_namespace, shared_with_group: invited_group)
        insert_members_to_click_house([member])
        insert_group_group_links_to_click_house([link])
        link.destroy!

        expect(result).to include(
          group_group_links: {
            missing_from_click_house_count: 0,
            extra_in_click_house_count: 1,
            missing_from_click_house_user_ids: [],
            extra_in_click_house_user_ids: [user.id]
          }
        )
      end
    end

    context 'with a personal namespace' do
      let_it_be_with_refind(:personal_namespace) { create(:user_namespace) }

      subject(:result) do
        described_class.new(personal_namespace, billed_user_ids: personal_namespace.billed_user_ids).result
      end

      before_all do
        create(:gitlab_subscription, :premium, namespace: personal_namespace)
      end

      it 'reports the totals without a total difference' do
        expect(result).to eq(
          Labkit::Fields::GL_ROOT_NAMESPACE_ID => personal_namespace.id,
          namespace_type: 'User',
          plan_name: 'premium',
          Labkit::Fields::GL_ORGANIZATION_ID => personal_namespace.organization_id,
          production_billable_total: 1,
          click_house_billable_total: 1
        )
      end
    end
  end
end
