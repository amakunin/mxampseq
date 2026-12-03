process SAVONT_ASV {
    tag "${meta.id}"
    label 'process_medium'
    label 'process_long'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/savont:0.8.0--hec9b1f2_0'
        : 'biocontainers/savont:0.8.0--hec9b1f2_0'}"

    input:
    tuple val(meta), path(reads), val(sample_header), val(sample_string), val(pooled)

    output:
    path ("*_feature-table.tsv"), emit: asv
    path ("*_final_asvs.fasta"), emit: fasta
    path ("*_final_assignments.tsv"), emit: clusters
    // tuple val(meta), path("*_stats.tsv"), emit: stats
    path ("savont_asv_*/temp/*"), optional: true, emit: temp
    tuple val(meta), path("savont_asv_*"), val(sample_string), emit: output_folder
    path ("*_savont.log"), emit: log
    tuple val(meta), val(sample_string), eval("cat savont_status.txt"), emit: status
    tuple val("${task.process}"), val('savont'), eval("savont --version 2>&1 | cut -d ' ' -f 2"), topic: versions, emit: versions_savont

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    def args = task.ext.args ?: ''
    def reads_cmd = pooled ? "--pooled-samples ${reads instanceof List ? reads.join(' ') : reads}" : "${reads}"
    """
    set +e
    savont asv \\
        -t ${task.cpus} \\
        ${args} \\
        -o savont_asv_${prefix} \\
        ${reads_cmd} > ${prefix}_savont.log 2>&1
    savont_exit=\$?
    set -e

    # concatenate logs
    for savont_log in savont_asv_${prefix}/savont_*.log; do
        if [ -f "\$savont_log" ]; then
            cat "\$savont_log" >> ${prefix}_savont.log
        fi
    done

    # successful run
    if [ "\$savont_exit" -eq 0 ]; then
        # adjust sample naming
        sed '1s/.*/${sample_header}/' savont_asv_${prefix}/feature-table.tsv > ${prefix}_feature-table.tsv

        # output count per sample - disabled for now, can be implemented by copying from ampliseq/bin
        # savont_asv_stats.sh ${prefix}_feature-table.tsv >${prefix}_stats.tsv

        cp savont_asv_${prefix}/final_asvs.fasta ${prefix}_final_asvs.fasta
        cp savont_asv_${prefix}/final_assignments.tsv ${prefix}_final_assignments.tsv
        status=success
    # low coverage error - create empty outputs
    elif grep -Fq 'Less than 0.1% of SNPmers have counts > 1 in both strands and > 2 multiplicity. This may indicate a problem with the input data or very low coverage. Consider using --single-strand' ${prefix}_savont.log || grep -Fq 'No k-mers found. Exiting.' ${prefix}_savont.log; then
        mkdir -p savont_asv_${prefix}/temp
        : > ${prefix}_feature-table.tsv
        : > ${prefix}_final_asvs.fasta
        : > ${prefix}_final_assignments.tsv
        if grep -Fq 'No k-mers found. Exiting.' ${prefix}_savont.log; then
            status=skipped_no_kmers
        else
            status=skipped_low_coverage
        fi
    # other errors
    else
        cat ${prefix}_savont.log >&2
        exit "\$savont_exit"
    fi

    printf '%s\\n' "\$status" > savont_status.txt
    """
}
