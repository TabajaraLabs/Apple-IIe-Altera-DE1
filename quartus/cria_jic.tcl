# depois de compilar: imagem para a memoria de configuracao EPCS4 (gravar com a chave em RUN)
set f output_files/apple2e_de1
if {[catch {exec quartus_cpf -c -d EPCS4 -s EP2C20 $f.sof $f.jic} r]} { post_message -type warning "jic: $r" } else { post_message "jic criado" }
