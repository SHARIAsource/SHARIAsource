class NamedFilter < ActiveRecord::Base
  belongs_to :language, required: false
  belongs_to :user, required: false
  belongs_to :topic, required: false
  belongs_to :theme, required: false
  belongs_to :region, required: false
  belongs_to :era, required: false
  belongs_to :document_type, required: false
  belongs_to :project, required: false
  belongs_to :parent, class_name: 'NamedFilter', required: false
  has_many :children, class_name: 'NamedFilter', foreign_key: 'parent_id'
  has_and_belongs_to_many :named_filter_documents, class_name: 'Document',
    join_table: :named_filter_documents
  has_and_belongs_to_many :named_filter_additional_documents, class_name: 'Document',
    join_table: :named_filter_additional_documents
  has_and_belongs_to_many :named_filter_excluded_documents, class_name: 'Document',
    join_table: :named_filter_excluded_documents
  validates :name, presence: true
  validate :dates_are_days_the_columns_hold

  alias :contributor :user

  attr_accessor :quick_create_url

  default_scope { order('priority asc') }

  private

  # A date column holds the days of the Gregorian calendar, also before
  # 1582. A date sent with other numbers is not saved as it was sent:
  # 1440-02-30 is cast to nil, and 1300-02-29 is a leap day to Ruby, which
  # Postgres refuses. See #177.
  def dates_are_days_the_columns_hold
    { date_from: 'Start', date_to: 'End' }.each do |field, verb|
      next if public_send("#{field}_before_type_cast").blank?

      date = public_send(field)
      next if date && Date.valid_date?(date.year, date.month, date.day, Date::GREGORIAN)

      errors.add(field, "is not a day a named filter can store. #{verb} the range a day earlier, " \
                        'or on the first day of the next month.')
    end
  end
end
