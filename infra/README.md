# EcoTrack DevOps layer (INT333)

Terraform -> Ansible -> Nagios (Puppet to be added). The EcoTrack app itself is unchanged
except two tiny fixes (see "App changes" below).

```
Developer host (control node)                KVM / libvirt
  terraform apply  ──creates──────────────►  app-node (Ubuntu 22.04)   monitor-node (Ubuntu 22.04)
        │ writes inventory.ini                  Docker Compose stack       Nagios Core + Apache
        ▼                                       NRPE agent  ◄──checks───── check_http / check_nrpe
  ansible-playbook site.yml ──SSH────────────►  (configures both VMs)
GitHub Actions: CI checks only (does not touch the VMs)
```

## 1. Prerequisites (Ubuntu host with hardware virtualisation)
```bash
sudo apt install -y qemu-kvm libvirt-daemon-system libvirt-clients rsync
sudo usermod -aG libvirt $USER   # log out/in afterwards
virsh -c qemu:///system list --all          # must work without error
ssh-keygen -t ed25519                         # if ~/.ssh/id_ed25519 does not exist
# install terraform (HashiCorp docs) and ansible:  pipx install --include-deps ansible
ansible-galaxy collection install -r infra/ansible/requirements.yml
```
Machine needs ~8 GB RAM free (app-node 4 GB, monitor-node 1 GB) and ~35 GB disk.

## 2. Provision (Terraform)
```bash
cd infra/terraform
terraform init
terraform validate
terraform plan
terraform apply          # creates 2 VMs, writes ../ansible/inventory.ini
terraform output
```

## 3. Configure + deploy (Ansible)
```bash
cd ../ansible
cp group_vars/all/vault.yml.example group_vars/all/vault.yml   # edit values
ansible-vault encrypt group_vars/all/vault.yml                 # optional but recommended
ansible all -m ping                                            # connectivity
ansible-playbook site.yml --ask-vault-pass                     # (drop flag if not encrypted)
ansible-playbook site.yml --ask-vault-pass                     # 2nd run: expect changed=0 (idempotency)
ansible-playbook site.yml --tags nagios --ask-vault-pass       # tags: common docker app nagios nrpe
```
First run takes several minutes (Docker image builds). Then open:
- App: `http://<app-node-ip>:3000`   API health: `http://<app-node-ip>:5000/api/v1/health`
- Grafana `:3001`, Prometheus `:9090`
- Nagios: `http://<monitor-node-ip>/nagios4` (user `nagiosadmin`, password = `vault_nagios_password`)

## 4. Demo: failure and recovery
```bash
ssh devops@<app-node-ip> 'docker stop ecotrack-backend'     # Nagios: Backend Health -> CRITICAL in ~2 min
ssh devops@<app-node-ip> 'docker start ecotrack-backend'    # -> back to OK
```
Take screenshots with timestamps. Also screenshot `terraform apply`, the Ansible PLAY RECAP
(first run and second run with changed=0), and `docker ps` on app-node.

## 5. Teardown / rebuild
```bash
cd infra/terraform && terraform destroy
```

## App changes (needed to run without cloud accounts)
1. `backend/src/config/redis.js`: TLS is now enabled only for `rediss://` URLs (it was hardcoded `true`,
   which breaks a plain local Redis container).
2. `frontend/Dockerfile`: `ARG NEXT_PUBLIC_BACKEND_URL`, because Next.js bakes `NEXT_PUBLIC_*` into the
   bundle at build time and `.env` is excluded by `.dockerignore`.
3. `docker-compose.local.yml` adds MongoDB + Redis (override file; the original compose is untouched).

## Troubleshooting
- `terraform apply`: "Could not open ... Permission denied" (AppArmor): set `security_driver = "none"` in
  `/etc/libvirt/qemu.conf`, then `sudo systemctl restart libvirtd`.
- `default` network/pool missing: `virsh net-start default && virsh net-autostart default`;
  `virsh pool-list --all`.
- Provider schema errors: this config targets `dmacvicar/libvirt` 0.8.x (pinned). 0.9+ changed the schema.
- Nagios section (Apache conf names, config includes) is the most likely to need a small tweak on first run;
  `sudo /usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg` tells you what is wrong.
- Backend `HEALTHCHECK` inside `backend/Dockerfile` calls `/health` (404); Compose overrides it with the
  correct `/api/v1/health`, so it works, but fixing the Dockerfile line is a good cleanup.
