# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authz::GranularScopes::UserApplicationBoundaryRule, feature_category: :permissions do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:user) { create(:user, :with_namespace) }
  let_it_be(:member_project) { create(:project, :private, developers: user) }
  let_it_be(:private_group) { create(:group, :private) }

  let(:rule) { described_class.new(user) }

  describe '#allowed_access?' do
    where(:access, :allowed) do
      :personal_projects    | false
      'personal_projects'   | false
      :all_memberships      | true
      :selected_memberships | true
      :user                 | true
      :instance             | true
      :unknown              | false
      nil                   | false
    end

    with_them do
      it { expect(rule.allowed_access?(access)).to be(allowed) }
    end
  end

  describe '#allowed_resource?' do
    where(:resource, :allowed) do
      ref(:member_project) | true
      ref(:private_group)  | false
    end

    with_them do
      it { expect(rule.allowed_resource?(resource)).to be(allowed) }
    end
  end

  describe '#personal_projects_namespace' do
    it 'raises' do
      expect { rule.personal_projects_namespace }.to raise_error(Authz::GranularScopes::AccessNotAllowedError)
    end
  end
end
