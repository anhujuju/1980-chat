class DataImport::ContactCsvRowNormalizer
  HEADER_ALIASES = {
    'nombre' => 'name',
    'nombres' => 'first_name',
    'nombre_completo' => 'name',
    'full_name' => 'name',
    'telefono' => 'phone_number',
    'telefono_movil' => 'phone_number',
    'numero_telefono' => 'phone_number',
    'numero_de_telefono' => 'phone_number',
    'phone' => 'phone_number',
    'telephone' => 'phone_number',
    'tel' => 'phone_number',
    'celular' => 'phone_number',
    'movil' => 'phone_number',
    'whatsapp' => 'phone_number',
    'correo' => 'email',
    'correo_electronico' => 'email',
    'identificador' => 'identifier',
    'documento' => 'identifier',
    'primer_nombre' => 'first_name',
    'apellido' => 'last_name',
    'apellidos' => 'last_name',
    'etiquetas' => 'labels',
    'tags' => 'labels',
    'empresa' => 'company_name',
    'company' => 'company_name',
    'ciudad' => 'city'
  }.freeze

  def initialize(row)
    @row = row
  end

  def to_h
    normalized = normalize_headers
    normalized['name'] = derived_name(normalized) if normalized['name'].blank?
    normalized
  end

  private

  attr_reader :row

  def normalize_headers
    row.to_h.each_with_object({}) do |(header, value), normalized|
      normalized_header = header.to_s.parameterize(separator: '_')
      canonical_header = HEADER_ALIASES.fetch(normalized_header, normalized_header)
      normalized[canonical_header] = value if normalized[canonical_header].blank?
    end
  end

  def derived_name(normalized)
    [normalized['first_name'], normalized['last_name']].compact_blank.join(' ')
  end
end
