function docx2pdf --wraps='libreoffice --headless --convert-to pdf *.docx' --description 'alias docx2pdf=libreoffice --headless --convert-to pdf *.docx'
    libreoffice --headless --convert-to pdf *.docx $argv
end
