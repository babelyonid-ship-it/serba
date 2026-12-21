# frozen_string_literal: true

class CreatePAiProjectMemories < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def up
    create_table :p_ai_project_memories,
      primary_key: [:id, :created_at], options: 'PARTITION BY RANGE (created_at)' do |t|
      t.bigserial :id, null: false
      t.bigint :project_id, null: false
      t.bigint :user_id, null: false
      t.bigint :source_workflow_id
      t.datetime_with_timezone :created_at, null: false
      t.boolean :confidential, null: false, default: false
      t.text :summary, null: false, limit: 200
      t.text :content, null: false, limit: 2048

      t.index [:user_id, :project_id, :created_at],
        name: 'index_p_ai_project_memories_on_user_id_project_id_created_at'
      t.index [:project_id, :created_at], name: 'index_p_ai_project_memories_on_project_id_and_created_at'
      t.index :source_workflow_id, where: 'source_workflow_id IS NOT NULL',
        name: 'index_p_ai_project_memories_on_source_workflow_id'
    end
  end

  def down
    drop_table :p_ai_project_memories
  end
end
