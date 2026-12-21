# frozen_string_literal: true

# Wraps 'enforcing job token policies' for work item REST endpoints. `job_token_path` is a lambda taking
# a project. Only project-scoped routes are covered: they go through `find_project!`, which calls
# `authorize_job_token_policies!`.
RSpec.shared_examples 'a work item endpoint enforcing job token policies' do
  it_behaves_like 'enforcing job token policies', :read_work_items,
    allow_public_access_for_enabled_project_features: :issues do
    let(:request) do
      get api(job_token_path.call(source_project)), params: { job_token: target_job.token }
    end
  end
end
