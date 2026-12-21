# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Helpers::WorkItems::Authorization, feature_category: :portfolio_management do
  using RSpec::Parameterized::TableSyntax

  # `freeze: false` is required in this spec: the bare helper instance is a non-AR subject that
  # cannot be deep-frozen. Do not convert it to `let_it_be_with_reload`/`refind`.
  let_it_be(:helper, freeze: false) do
    Class.new.include(API::Helpers).include(described_class).new
  end

  let_it_be(:user) { create(:user) }
  let_it_be(:work_item) { create(:work_item) }

  before do
    allow(helper).to receive(:current_user).and_return(user)
  end

  describe '#check_work_item_rest_api_feature_flag!' do
    subject(:check) { helper.check_work_item_rest_api_feature_flag! }

    context 'when the feature flag is enabled for the user' do
      it 'permits the request' do
        expect(helper).not_to receive(:not_found!)

        check
      end
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(work_item_rest_api: false)
      end

      it 'returns not found' do
        expect(helper).to receive(:not_found!)

        check
      end
    end
  end

  describe '#authorize_work_item_feature!' do
    subject(:authorize) { helper.authorize_work_item_feature!(work_item) }

    it 'gates on the feature flag before checking the work item' do
      expect(helper).to receive(:check_work_item_rest_api_feature_flag!).ordered
      expect(Ability).to receive(:allowed?).with(user, :read_work_item, work_item).ordered.and_return(true)

      authorize
    end

    context 'when the user can read the work item' do
      before_all do
        work_item.project.add_guest(user)
      end

      it 'permits the request' do
        expect(helper).not_to receive(:not_found!)

        authorize
      end
    end

    context 'when the user cannot read the work item' do
      it 'returns not found rather than forbidden' do
        expect(helper).to receive(:not_found!).with('Work Item')
        expect(helper).not_to receive(:forbidden!)

        authorize
      end
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(work_item_rest_api: false)
        stub_ability(user, work_item, read_work_item: true)
      end

      it 'returns not found' do
        expect(helper).to receive(:not_found!)

        authorize
      end
    end
  end

  describe '#build_boundary' do
    let_it_be(:member) { create(:user) }
    let_it_be(:non_member) { create(:user) }
    let_it_be(:group) { create(:group, :private, reporters: member) }
    let_it_be(:project) { create(:project, :private, group: group) }

    let(:current_user) { member }

    subject(:boundary) { helper.build_boundary(boundary_type, :id) }

    before do
      allow(helper).to receive_messages(params: { id: container_id }, initial_current_user: current_user)
    end

    context 'with a project boundary' do
      let(:boundary_type) { :project }
      let(:container_id) { project.id }

      it { is_expected.to have_attributes(boundary: project) }

      context 'when the caller cannot read the project' do
        let(:current_user) { non_member }

        it { is_expected.to be_nil }
      end

      context 'when the project does not exist' do
        let(:container_id) { non_existing_record_id }

        it { is_expected.to be_nil }
      end
    end

    context 'with a group boundary' do
      let(:boundary_type) { :group }
      let(:container_id) { group.id }

      it { is_expected.to have_attributes(boundary: group) }

      context 'when the caller cannot read the group' do
        let(:current_user) { non_member }

        it { is_expected.to be_nil }
      end
    end

    context 'with a user boundary' do
      let(:boundary_type) { :user }
      let(:container_id) { nil }
      let(:current_user) { non_member }

      it { is_expected.to have_attributes(class: ::Authz::Boundary::NilBoundary, boundary: :user) }
    end

    context 'with a container a non-member can see' do
      let_it_be(:public_group) { create(:group, :public) }
      let_it_be(:public_project) { create(:project, :public, group: public_group) }
      let_it_be(:internal_group) { create(:group, :internal) }
      let_it_be(:internal_project) { create(:project, :internal, group: internal_group) }

      let(:current_user) { non_member }
      let(:container_id) { container.id }

      where(:case_name, :boundary_type, :container) do
        'a public project'    | :project | ref(:public_project)
        'a public group'      | :group   | ref(:public_group)
        'an internal project' | :project | ref(:internal_project)
        'an internal group'   | :group   | ref(:internal_group)
      end

      with_them do
        it { is_expected.to have_attributes(boundary: container) }
      end
    end
  end

  describe '#namespace_path_boundary' do
    let_it_be(:member) { create(:user) }
    let_it_be(:group) { create(:group, :private, reporters: member) }
    let_it_be(:project) { create(:project, :private, group: group) }

    let(:current_user) { member }

    subject(:boundary) { helper.namespace_path_boundary }

    before do
      allow(helper).to receive_messages(params: { id: path }, initial_current_user: current_user)
    end

    context 'with a project path' do
      let(:path) { project.full_path }

      it { is_expected.to eq(project) }

      context 'when the caller cannot read the project' do
        let(:current_user) { create(:user) }

        it { is_expected.to be_nil }
      end
    end

    context 'with a group path' do
      let(:path) { group.full_path }

      it { is_expected.to eq(group) }

      context 'when the caller cannot read the group' do
        let(:current_user) { create(:user) }

        it { is_expected.to be_nil }
      end
    end
  end
end
