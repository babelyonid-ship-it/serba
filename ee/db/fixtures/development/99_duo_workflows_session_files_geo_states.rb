# frozen_string_literal: true

# Sorts after 99_duo_workflows_session_files.rb, which seeds a single session file.
# One row per verification shape: pending, succeeded and failed, so it creates the missing parents.
Gitlab::Seeder.quiet do
  states = Geo::VerificationState::VERIFICATION_STATE_VALUES
  pending = {
    verification_state: states[:verification_pending],
    verification_started_at: nil,
    verification_retry_at: nil,
    verification_retry_count: 0,
    verified_at: nil,
    verification_checksum: nil,
    verification_failure: nil
  }
  shapes = [
    pending,
    pending.merge(
      verification_state: states[:verification_succeeded],
      # State tables store the hex checksum as text, as production writes it.
      verification_checksum: Digest::SHA256.hexdigest('duo-workflows-session-file-states-seed'),
      verified_at: Time.current
    ),
    pending.merge(
      verification_state: states[:verification_failed],
      verification_failure: 'Seeded verification failure'.ljust(255, '!'),
      verification_retry_count: 1,
      verification_retry_at: 1.hour.from_now
    )
  ]

  files = Ai::DuoWorkflows::SessionFile.order(:id).limit(shapes.size).to_a
  workflow = files.filter_map(&:workflow).first

  if files.size < shapes.size && workflow.nil?
    project = Project.not_mass_generated.first
    next warn "\nSkipping duo_workflows_session_file_states seeds: no project available" unless project

    workflow = Ai::DuoWorkflows::Workflow.create!(
      project: project,
      user: project.creator,
      goal: 'Seeded Duo session for Geo verification states'
    )
  end

  image_path = Rails.root.join('spec/fixtures/dk.png')

  (shapes.size - files.size).times do
    # Local storage moves the uploaded file, so hand it a copy of the fixture.
    tempfile = Tempfile.new('session_file')
    tempfile.close
    FileUtils.copy(image_path, tempfile.path)

    files << Ai::DuoWorkflows::SessionFile.create!(
      workflow: workflow,
      file: UploadedFile.new(tempfile.path, filename: 'dk.png', content_type: 'image/png'),
      size: File.size(image_path),
      content_type: 'image/png'
    )
  end

  rows = files.zip(shapes).map do |file, shape|
    shape.merge(duo_workflows_session_file_id: file.id, project_id: file.project_id, namespace_id: file.namespace_id)
  end

  Geo::DuoWorkflowsSessionFileState.insert_all(rows, unique_by: :duo_workflows_session_file_id)

  print '.'
end
