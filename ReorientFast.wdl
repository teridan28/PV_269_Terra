version 1.0

workflow ReorientFast {
  input {
    File assembly_fasta
    File reference_fasta = "gs://gcp-public-data--broad-references/hg38/v0/Homo_sapiens_assembly38.fasta"
  }

  call SplitFasta { input: assembly_fasta = assembly_fasta }

  scatter (seq_fasta in SplitFasta.sequences) {
    call FindFlip {
      input: seq_fasta = seq_fasta, reference_fasta = reference_fasta
    }
    call Orient {
      input: seq_fasta = seq_fasta, flip_flag = FindFlip.flip_flag
    }
  }

  call Merge { input: parts = Orient.oriented }

  output {
    File oriented_fasta = Merge.oriented_fasta
  }
}

task SplitFasta {
  input {
    File assembly_fasta
  }
  Int disk_gb = ceil(size(assembly_fasta, "GB") * 3) + 10

  command <<<
    seqkit split -s 1 -O split ~{assembly_fasta}
  >>>

  output {
    Array[File] sequences = glob("split/*")
  }

  runtime {
    docker: "quay.io/biocontainers/seqkit:2.14.0--hb192632_0"
    cpu: 1
    memory: "4 GB"
    disks: "local-disk ~{disk_gb} HDD"
  }
}

task FindFlip {
  input {
    File seq_fasta
    File reference_fasta
  }
  Int disk_gb = ceil(size(seq_fasta, "GB") + size(reference_fasta, "GB") * 3) + 20

  command <<<
    minimap2 -x asm5 -t 4 --secondary=no ~{reference_fasta} ~{seq_fasta} > aln.paf
    awk '{s[$5]+=$10} END{ if (s["-"]>s["+"]) print "true"; else print "false" }' aln.paf > flag.txt
    # pokud se nic nezarovnalo, awk vypíše "false" (0 > 0 neplatí)
  >>>

  output {
    Boolean flip_flag = read_boolean("flag.txt")
  }

  runtime {
    docker: "quay.io/biocontainers/minimap2:2.31--h118bc1c_0"
    cpu: 4
    memory: "24 GB"
    disks: "local-disk ~{disk_gb} HDD"
  }
}

task Orient {
  input {
    File seq_fasta
    Boolean flip_flag
  }
  Int disk_gb = ceil(size(seq_fasta, "GB") * 3) + 10

  command <<<
    if ~{flip_flag}; then
      seqkit seq -r -p -t dna ~{seq_fasta} > out.fa
    else
      cp ~{seq_fasta} out.fa
    fi
  >>>

  output {
    File oriented = "out.fa"
  }

  runtime {
    docker: "quay.io/biocontainers/seqkit:2.14.0--hb192632_0"
    cpu: 1
    memory: "2 GB"
    disks: "local-disk ~{disk_gb} HDD"
  }
}

task Merge {
  input {
    Array[File] parts
  }
  Int disk_gb = ceil(size(parts, "GB") * 2) + 10

  command <<<
    cat ~{sep=" " parts} > oriented.fa
  >>>

  output {
    File oriented_fasta = "oriented.fa"
  }

  runtime {
    docker: "ubuntu:22.04"
    cpu: 1
    memory: "2 GB"
    disks: "local-disk ~{disk_gb} HDD"
  }
}
