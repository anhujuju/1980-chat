class DataImport::CsvDelimiterDetector
  CANDIDATES = [',', ';', "\t"].freeze

  def self.detect(data)
    header_line = data.each_line.find(&:present?).to_s
    CANDIDATES.max_by do |separator|
      CSV.parse_line(header_line, col_sep: separator)&.length.to_i
    rescue CSV::MalformedCSVError
      0
    end
  end
end
