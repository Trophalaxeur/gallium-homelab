resource "proxmox_virtual_environment_container" "immich" {
  description  = "Immich — self-hosted photo/video backup (Docker Compose, ML enabled)"
  node_name    = var.proxmox_node
  vm_id        = var.immich_vmid
  started      = true
  unprivileged = true
  tags         = ["immich", "photos", "homelab"]

  initialization {
    hostname = "immich"

    ip_config {
      ipv4 {
        address = "${var.immich_ip}/24"
        gateway = var.gateway
      }
    }

    user_account {
      keys = [trimspace(var.ssh_public_key)]
    }
  }

  # Console button opens a root shell: the LXC root password is locked and only
  # root@pam holds VM.Console, so this is the password-free rescue path.
  console {
    type = "shell"
  }

  # The root account (keys, password) is only applied at creation. Key rotation
  # and password locking go through Ansible, never through a container recreation.
  lifecycle {
    ignore_changes = [initialization[0].user_account]
  }

  operating_system {
    template_file_id = var.immich_lxc_template
    type             = "debian"
  }

  cpu {
    cores = 4
  }

  memory {
    # ML complet activé (face recognition + smart search CLIP) — décision
    # Révision 3 de ~/.claude/plans/backup-strategy.md, sizing généreux
    # assumé plutôt que throttled. Vérifié 2026-07-06 : gallium a 30 Gi RAM
    # total / 21 Gi libres avant cette LXC — 6 Go dédiés tient large.
    dedicated = 6144
    swap      = 0
  }

  disk {
    datastore_id = var.lxc_datastore
    # rootfs OS + images Docker (server/ML/postgres/redis). Les photos ne
    # sont PAS ici — dataset ZFS séparé monté ci-dessous (backup=no).
    size = 20
  }

  # Bind-mount du dataset ZFS créé par le play Ansible "Provision ZFS
  # datasets". Exclu de PBS : protégé par sanoid (template_photos) +
  # rclone (Scaleway/HDD) à la place.
  # ⚠️ Le token terraform@pve!terraform_token (scopé, pas root@pam) ne peut PAS
  # créer ce bloc lui-même — l'API Proxmox refuse "mount point type bind" hors
  # root@pam. Il a donc été posé une fois manuellement via la console root
  # (`pct set 104 -mp0 ...`, cf. next-steps.md 2026-07-06) puis déclaré ici tel
  # quel pour que Terraform le voie au refresh et cesse de vouloir le détruire
  # (une valeur absente du .tf force le remplacement complet du conteneur).
  # Procédure si cette LXC est un jour recréée de zéro (LXC détruite, ou
  # `terraform apply` de remplacement) : le apply échouera sur CE bloc (403)
  # tant que le conteneur n'existe pas déjà avec ce mount_point posé
  # manuellement. 1) Commenter temporairement ce bloc `mount_point` entier.
  # 2) `terraform apply` (crée la LXC sans le mount). 3) Reposer le bind-mount
  # à la main via la console root : `pct set <vmid> -mp0
  # /rpool/data/immich-photos,mp=/mnt/immich-photos,backup=0`. 4) Décommenter
  # ce bloc et relancer `terraform apply` — il ne devrait alors plus montrer
  # de diff (cf. next-steps.md 2026-07-06 pour le déroulé déjà vécu une fois).
  mount_point {
    volume = "/rpool/data/immich-photos"
    path   = "/mnt/immich-photos"
    backup = false
  }

  network_interface {
    name   = "eth0"
    bridge = "vmbr0"
  }

  features {
    nesting = true
    # keyctl=1 is set on Proxmox (`pct config 104`), originally by hand: the API
    # token cannot change it (403, root@pam only — same restriction as the
    # mount_point). bpg/proxmox < 0.121 always read it back as false, so this
    # used to declare false to avoid a phantom drift; >= 0.121 (main.tf
    # constraint) reads the real value. Must stay true: a plan showing
    # keyctl true -> false means a wrong provider, never apply it.
    keyctl = true
  }

  startup {
    order = 5
  }
}

output "immich_ip" {
  value = var.immich_ip
}
