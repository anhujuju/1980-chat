class MakePhoneNumberNullableInChannelVoice < ActiveRecord::Migration[7.0]
  def up
    # Remover el índice único existente
    remove_index :channel_voice, :phone_number if index_exists?(:channel_voice, :phone_number)
    
    # Cambiar columna a nullable
    change_column_null :channel_voice, :phone_number, true
    
    # Agregar índice único parcial (solo para registros con phone_number)
    add_index :channel_voice, :phone_number, unique: true, where: "phone_number IS NOT NULL"
  end

  def down
    # Remover índice parcial
    remove_index :channel_voice, :phone_number if index_exists?(:channel_voice, :phone_number)
    
    # Revertir a NOT NULL (solo si no hay registros NULL)
    change_column_null :channel_voice, :phone_number, false
    
    # Restaurar índice único original
    add_index :channel_voice, :phone_number, unique: true
  end
end
