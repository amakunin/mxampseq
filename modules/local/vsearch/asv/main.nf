process VSEARCH_ASV {
    tag "$meta.id"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/vsearch:2.31.0--hd2be7a0_0' :
        'quay.io/biocontainers/vsearch:2.31.0--hd2be7a0_0' }"

    input:
    tuple val(meta), path(nonchim_fasta)

    output:
    tuple val(meta), path("asv.fasta"), emit: asv_fasta
    tuple val(meta), path("asv_table.tsv"), emit: asv_table
    tuple val(meta), path("asv.log"), emit: log
    tuple val("${task.process}"), val('vsearch'), eval('vsearch --version 2>&1 | sed -n "1s/.*v\\([0-9.]*\\).*/\\1/p"'), emit: versions_vsearch, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:

    """
    # concatenate non-chimeric fasta files into a single combined.fasta file
    # add sample IDs to the headers
    for f in ${nonchim_fasta}; do \\
        sample="\${f%.nonchimeras.fasta}"; \\
        awk -v sample="\$sample" '
        /^>/ {
            sub(/[[:space:]].*\$/, "")
            sub(/\$/, ";sample=" sample)
        } { print }' "\$f"; \\
    done > combined.fasta

    vsearch \\
        --cluster_size combined.fasta \\
        --id 1.0 --iddef 1 \\
        --sizein \\
        --centroids asv.fasta \\
        --otutabout asv_table.tsv \\
        --relabel vsearch_${meta.target}_\\
        --threads $task.cpus \\
        --no_progress 2>&1 | tee asv.log
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch asv.fasta
    touch asv_table.tsv
    touch asv.log
    """
}
