# frozen_string_literal: true

# Seeds ai_flow_schedules so migrations touching the table are exercised by
# db:migrate:multi-version-upgrade (tables without seed data are never covered).
class Gitlab::Seeder::AiFlowSchedules # rubocop:disable Style/ClassAndModuleChildren -- seeder convention
  def seed!
    if Ai::FlowSchedule.exists?
      print '.'
      return
    end

    # The trigger's catalog consumer hangs off the root ancestor group, so a
    # project in a personal namespace cannot carry one.
    project = Project.not_mass_generated.joins(:group).first
    return warn "\nSkipping ai_flow_schedules seeds: no group project available" unless project

    FactoryBot.create(
      :ai_flow_schedule,
      :inactive,
      flow_trigger: create_trigger(project),
      description: 'Seeded weekly flow schedule'
    )
    print '.'
  end

  private

  def create_trigger(project)
    # Scheduled automations are gated behind the beta setting, off by default in a
    # fresh GDK. The validation reads the cached copy, which the write does not refresh.
    Gitlab::CurrentSettings.update!(instance_level_ai_beta_features_enabled: true)
    Gitlab::CurrentSettings.expire_current_application_settings

    group = project.root_ancestor
    item = FactoryBot.create(:ai_catalog_flow, organization: project.organization)

    # :autonomous makes this a catalog-backed scheduled trigger. What it would build lands
    # outside the project's organization or project membership, so each record is passed.
    FactoryBot.create(
      :ai_flow_trigger,
      :autonomous,
      project: project,
      autonomous_service_account: autonomous_account_for(project),
      ai_catalog_item_consumer: FactoryBot.create(
        :ai_catalog_item_consumer,
        :child_item_consumer,
        project: project,
        item: item,
        parent_item_consumer: FactoryBot.create(
          :ai_catalog_item_consumer,
          :parent_item_consumer,
          group: group,
          item: item,
          service_account: service_account_in(project, provisioned_by_group: group, developer_of: project)
        )
      ),
      description: 'Seeded scheduled flow trigger'
    )
  end

  # @note Mirrors ProvisionAutonomousServiceAccountService: the run time eligibility
  #   check wants an account scoped to the project and a member of it, never an owner.
  def autonomous_account_for(project)
    service_account_in(project, composite_identity_enforced: false,
      provisioned_by_project: project, developer_of: project)
  end

  def service_account_in(project, **attrs)
    username = "flow_schedule_sa_#{SecureRandom.hex(4)}"

    FactoryBot.create(:service_account, organization: project.organization, username: username,
      email: "#{User::SERVICE_ACCOUNT_PREFIX}_#{username}@#{User::NOREPLY_EMAIL_DOMAIN}", **attrs)
  end
end

Gitlab::Seeder.quiet do
  puts "\nGenerating ai_flow_schedules"

  Gitlab::Seeder::AiFlowSchedules.new.seed!
rescue StandardError => e
  warn "\nError seeding ai_flow_schedules: #{e}"
end
