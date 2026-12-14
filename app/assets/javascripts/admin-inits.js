var ready;

// TinyMCE 6 takes the styles off content pasted from outside the editor
// only in Chrome and Safari (paste_remove_styles_if_webkit). This does it
// in every browser, and keeps the structure: paragraphs, bold, links.
var removePastedStyles = function(editor, args) {
  if (!args.internal) $(args.node).find('[style]').removeAttr('style')
}

ready = function() {
  $(document).foundation()

  $('select[multiple]').select2({
    placeholder: 'Select an option'
  })

  tinymce.init({
    selector: 'textarea.wysiwyg',
    // TinyMCE 6 names the format and style drop-downs blocks and styles,
    // and the list buttons come from the lists plugin. It leaves out a
    // toolbar item it does not know without a message.
    toolbar: 'blocks styles | bold italic underline strikethrough superscript | bullist numlist blockquote | link unlink | image media table | undo redo | ltr rtl | code',
    plugins: 'link lists image table directionality media autosave code',
    browser_spellcheck: true,
    style_formats: [{
      title: 'Footnote',
      block: 'p',
      classes: 'ss-footnote'
    }],
    menubar: false,
    autosave_restore_when_empty: true,
    // The status bar holds the handle that makes the editor taller. Show
    // only the handle. The help hint is off without the help plugin.
    elementpath: false,
    branding: false,
    paste_postprocess: removePastedStyles,
    height: 250,
    extended_valid_elements : "iframe[src|frameborder|style|scrolling|class|width|height|name|align],script[async|src|charset]",
    content_css: $('meta[name="tinymce-content-css"]').attr('content')
  })

  tinymce.init({
    selector: 'textarea.wysiwyg-summary',
    toolbar: 'italic link unlink | bold italic underline strikethrough superscript | bullist numlist blockquote | image media | undo redo',
    plugins: 'link lists image media autosave',
    browser_spellcheck: true,
    menubar: false,
    autosave_restore_when_empty: true,
    elementpath: false,
    branding: false,
    paste_postprocess: removePastedStyles,
    height: 150,
    content_css: $('meta[name="tinymce-content-css"]').attr('content')
  })
}
$(document).on('page:change', ready);
$(document).on('turbolinks:load', ready);
