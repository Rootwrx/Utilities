function docxpdf --wraps='libreoffice --headless --convert-to pdf' --description 'alias docxpdf=libreoffice --headless --convert-to pdf'
    libreoffice --headless --convert-to pdf $argv
end
