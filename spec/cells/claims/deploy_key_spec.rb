# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Claim for DeployKey', feature_category: :cell do
  let_it_be(:user) { create(:user) }

  subject! { build(:deploy_key, user: user) }

  it_behaves_like 'creating new claims'
  it_behaves_like 'deleting existing claims'

  context 'when created with deploy_keys_projects_attributes' do
    let_it_be(:project) { create(:project) }

    subject! { build(:deploy_key, user: user, deploy_keys_projects_attributes: [{ project_id: project.id }]) }

    it_behaves_like 'creating new claims'
  end
end
