# ssh-keygen -o -t rsa -b 4096 -C "myousefnezhad@gmail.com" -f ~/.ssh/id_rsa
ssh-keygen -t ed25519 -a 100 -C "$(whoami)@$(hostname)"
