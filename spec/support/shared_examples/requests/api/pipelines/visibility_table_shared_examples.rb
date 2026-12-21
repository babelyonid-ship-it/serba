# frozen_string_literal: true

RSpec.shared_examples 'pipelines visibility table' do
  # Rows share these users because creating a user and membership per row made this table slow.
  let_it_be(:ci_users) do
    [[:non_member, true], [:non_member, false], [:guest, false], [:reporter, false]].to_h do |user_role, is_admin|
      [[user_role, is_admin], create(:user, admin: is_admin)]
    end
  end

  before_all do
    ci_users.each do |(user_role, _is_admin), ci_user|
      project.add_role(ci_user, user_role) unless user_role == :non_member
    end
  end

  let(:api_user) { user_role && ci_users.fetch([user_role, is_admin]) }

  let(:pipelines_api_path) do
    "/projects/#{project.id}/pipelines"
  end

  let(:response_200) do
    a_collection_containing_exactly(
      a_hash_including('sha', 'ref', 'status', 'web_url', 'id' => pipeline.id)
    )
  end

  let(:response_40x) do
    a_hash_including('message')
  end

  let(:expected_response) do
    if response_status == 200
      response_200
    else
      response_40x
    end
  end

  let(:api_response) { json_response }

  visibility_levels = {
    private: Gitlab::VisibilityLevel::PRIVATE,
    internal: Gitlab::VisibilityLevel::INTERNAL,
    public: Gitlab::VisibilityLevel::PUBLIC
  }

  builds_access_levels = {
    enabled: ProjectFeature::ENABLED,
    private: ProjectFeature::PRIVATE
  }

  # Rows are grouped by project settings so each group updates the project once.
  # Admins read pipelines without membership, and reporter is the lowest role that always can.
  # visibility_level, builds_access_level, public_builds, is_admin, user_role, response_status
  visibility_rows = [
    [:private,  :enabled, true,  false, nil,         404],
    [:private,  :enabled, true,  false, :non_member, 404],
    [:private,  :enabled, true,  false, :guest,      200],
    [:private,  :enabled, true,  false, :reporter,   200],

    [:private,  :enabled, false, false, nil,         404],
    [:private,  :enabled, false, false, :non_member, 404],
    [:private,  :enabled, false, false, :guest,      403],
    [:private,  :enabled, false, false, :reporter,   200],

    [:private,  :private, true,  false, nil,         404],
    [:private,  :private, true,  false, :non_member, 404],
    [:private,  :private, true,  false, :guest,      200],
    [:private,  :private, true,  false, :reporter,   200],

    [:private,  :private, false, false, nil,         404],
    [:private,  :private, false, false, :non_member, 404],
    [:private,  :private, false, false, :guest,      403],
    [:private,  :private, false, false, :reporter,   200],

    [:internal, :enabled, true,  false, nil,         404],
    [:internal, :enabled, true,  false, :non_member, 200],
    [:internal, :enabled, true,  false, :guest,      200],
    [:internal, :enabled, true,  false, :reporter,   200],

    [:internal, :enabled, false, false, nil,         404],
    [:internal, :enabled, false, false, :non_member, 403],
    [:internal, :enabled, false, false, :guest,      403],
    [:internal, :enabled, false, false, :reporter,   200],

    [:internal, :private, true,  false, nil,         404],
    [:internal, :private, true,  false, :non_member, 403],
    [:internal, :private, true,  false, :guest,      200],
    [:internal, :private, true,  false, :reporter,   200],

    [:internal, :private, false, false, nil,         404],
    [:internal, :private, false, false, :non_member, 403],
    [:internal, :private, false, false, :guest,      403],
    [:internal, :private, false, false, :reporter,   200],

    [:public,   :enabled, true,  false, nil,         200],
    [:public,   :enabled, true,  false, :non_member, 200],
    [:public,   :enabled, true,  false, :guest,      200],
    [:public,   :enabled, true,  false, :reporter,   200],

    [:public,   :enabled, false, false, nil,         403],
    [:public,   :enabled, false, false, :non_member, 403],
    [:public,   :enabled, false, false, :guest,      403],
    [:public,   :enabled, false, false, :reporter,   200],

    [:public,   :private, true,  false, nil,         403],
    [:public,   :private, true,  false, :non_member, 403],
    [:public,   :private, true,  false, :guest,      200],
    [:public,   :private, true,  false, :reporter,   200],

    [:public,   :private, false, false, nil,         403],
    [:public,   :private, false, false, :non_member, 403],
    [:public,   :private, false, false, :guest,      403],
    [:public,   :private, false, false, :reporter,   200],

    [:private,  :enabled, true,  true,  :non_member, 200],
    [:private,  :enabled, false, true,  :non_member, 200],
    [:private,  :private, true,  true,  :non_member, 200],
    [:private,  :private, false, true,  :non_member, 200],
    [:internal, :enabled, true,  true,  :non_member, 200],
    [:internal, :enabled, false, true,  :non_member, 200],
    [:internal, :private, true,  true,  :non_member, 200],
    [:internal, :private, false, true,  :non_member, 200],
    [:public,   :enabled, true,  true,  :non_member, 200],
    [:public,   :enabled, false, true,  :non_member, 200],
    [:public,   :private, true,  true,  :non_member, 200],
    [:public,   :private, false, true,  :non_member, 200]
  ]

  visibility_rows.group_by { |row| row.first(3) }.each do |settings, rows|
    visibility_level, builds_access_level, public_builds = settings

    context "with visibility_level: #{visibility_level}, builds_access_level: #{builds_access_level}, " \
      "public_builds: #{public_builds}" do
      before_all do
        # Reload, because the previous group's settings stay in memory after its rollback.
        project.reload.update!(
          visibility_level: visibility_levels.fetch(visibility_level),
          public_builds: public_builds
        )
        project.project_feature.update!(builds_access_level: builds_access_levels.fetch(builds_access_level))
      end

      rows.each do |*, is_admin, user_role, response_status|
        context "with is_admin: #{is_admin}, user_role: #{user_role.inspect}" do
          let(:is_admin) { is_admin }
          let(:user_role) { user_role }
          let(:response_status) { response_status }

          before do
            get api(pipelines_api_path, api_user, admin_mode: is_admin)
          end

          specify :aggregate_failures do
            expect(response).to have_gitlab_http_status(response_status)
            expect(api_response).to match(expected_response)
          end
        end
      end
    end
  end
end
