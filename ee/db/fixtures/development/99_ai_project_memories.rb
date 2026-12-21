# frozen_string_literal: true

# Seeds p_ai_project_memories: an entry written outside a session, one written from a session,
# and a confidential one.
Gitlab::Seeder.quiet do
  workflow = Ai::DuoWorkflows::Workflow.where.not(project_id: nil).order(:id).first

  unless workflow
    project = Project.order(:id).first
    next warn "\nSkipping ai_project_memories seeds: no project available" unless project

    workflow = Ai::DuoWorkflows::Workflow.create!(
      project: project,
      user: project.creator,
      goal: 'Seeded Duo session for project memory'
    )
  end

  project = workflow.project
  user = workflow.user

  rows = [
    {
      summary: 'Run `bundle exec rspec` with `--fail-fast` for large spec files',
      content: 'Large spec files time out locally. Pass `--fail-fast` to stop at the first failure.',
      confidential: false,
      source_workflow_id: nil
    },
    {
      summary: 'Regenerate db/structure.sql from a clean database',
      content: 'Reset db/structure.sql to master and run db:migrate before dumping, ' \
        'otherwise unrelated schema drift ends up in the diff.',
      confidential: false,
      source_workflow_id: workflow.id
    },
    {
      summary: 'Workaround from a confidential issue',
      content: 'Details are only visible to the author because the source issue is confidential.',
      confidential: true,
      source_workflow_id: workflow.id
    }
  ]

  rows.each do |row|
    if Ai::ProjectMemory.where(project_id: project.id, user_id: user.id, summary: row[:summary]).exists?
      puts "\nai_project_memories (#{row[:summary]}): already seeded"
      next
    end

    Ai::ProjectMemory.insert_all(
      [row.merge(project_id: project.id, user_id: user.id, created_at: Time.current)],
      unique_by: [:id, :created_at]
    )

    puts "\nai_project_memories (#{row[:summary]}): inserted 1 row"
  end
end
