class RegeneratePdfWorker
  include Sidekiq::Worker

  def perform(document_id, with_text = false)
    document = Document.find_by_id(document_id)
    return unless document
    document.regenerate_pdf(with_text)
  ensure
    # A failed rebuild keeps the old pages, so clear the flag either way.
    # The error still reaches Sidekiq, which retries the job.
    document&.update_column(:processing_pdf, false)
  end
end
