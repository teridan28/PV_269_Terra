version 1.0

workflow ReorientSlow {
  input {
    File assembly_fasta
    File reference_fasta = "gs://gcp-public-data--broad-references/hg38/v0/Homo_sapiens_assembly38.fasta"
  }

  call FindFlips {
    input: assembly_fasta = assembly_fasta, reference_fasta = reference_fasta
  }

  call Reorient {
    input: assembly_fasta = assembly_fasta, flip_list = FindFlips.flip_list
  }

  output {
    File oriented_fasta = Reorient.oriented_fasta
  }
}

task FindFlips {
  input {
    File assembly_fasta
    File reference_fasta
  }
  Int disk_gb = ceil(size(assembly_fasta, "GB") + size(reference_fasta, "GB") * 3) + 20

  command <<<
    minimap2 -x asm5 -t 8 --secondary=no ~{reference_fasta} ~{assembly_fasta} > aln.paf
    # sloupec 1 = kontig, 5 = vlákno, 10 = počet shodných bází
    awk '{s[$1,$5]+=$10; q[$1]=1} END{for(c in q) if(s[c,"-"]>s[c,"+"]) print c}' aln.paf > flip.txt
  >>>

  output {
    File flip_list = "flip.txt"
  }

  runtime {
    docker: "quay.io/biocontainers/minimap2:2.31--h118bc1c_0"
    cpu: 8
    memory: "32 GB"
    disks: "local-disk ~{disk_gb} HDD"
  }
}

task Reorient {
  input {
    File assembly_fasta
    File flip_list
  }
  Int disk_gb = ceil(size(assembly_fasta, "GB") * 3) + 10

  command <<<
    if [ -s ~{flip_list} ]; then
      seqkit grep -f ~{flip_list} ~{assembly_fasta} | seqkit seq -r -p -t dna > oriented.fa
      seqkit grep -v -f ~{flip_list} ~{assembly_fasta} >> oriented.fa
    else
      cp ~{assembly_fasta} oriented.fa
    fi
  >>>

  output {
    File oriented_fasta = "oriented.fa"
  }

  runtime {
    docker: "quay.io/biocontainers/seqkit:2.14.0--hb192632_0"
    cpu: 1
    memory: "4 GB"
    disks: "local-disk ~{disk_gb} HDD"
  }
}
