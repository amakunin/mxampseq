include { VSEARCH_FASTQFILTER } from '../../../modules/local/vsearch/fastqfilter'
include { VSEARCH_DEREPLICATE } from '../../../modules/local/vsearch/dereplicate'
include { VSEARCH_CLUSTER     } from '../../../modules/local/vsearch/cluster'
include { VSEARCH_UCHIME3_DENOVO } from '../../../modules/local/vsearch/uchime3denovo'
include { VSEARCH_ASV } from '../../../modules/local/vsearch/asv'

//
// Per sample x target consensus generation:
// fastq -> optional vsearch filtering + fasta conversion -> dereplicate (sizeout) -> cluster
// Clustering and optional fastq filtering parameters are taken from meta via conf/modules.config
//

workflow VSEARCH_CONSENSUS {

    take:
    ch_target_reads // channel: [ meta, fastq ], one element per sample x target

    main:

    VSEARCH_FASTQFILTER(ch_target_reads)

    // Only dereplicate if the filtered fasta is not empty
    VSEARCH_DEREPLICATE(VSEARCH_FASTQFILTER.out.fasta.filter { _meta, file -> file.size() > 0 })

    VSEARCH_CLUSTER(VSEARCH_DEREPLICATE.out.fasta)

    VSEARCH_UCHIME3_DENOVO(VSEARCH_CLUSTER.out.consensus)
    
    // Group nonchimeras by target and prepare for ASV aggregation
    def ch_nonchimeras_by_target = VSEARCH_UCHIME3_DENOVO.out.nonchimeras
        .map { meta, fasta -> tuple(meta.target, tuple(meta, fasta)) }
        .groupTuple(by: 0)
        .map { target, records ->
            def ordered = records.sort { a, b -> a[0].id <=> b[0].id }
            def target_meta = ordered[0][0] + [id: "vsearch_${target}"]
            tuple(target_meta, ordered.collect { _meta, fasta -> fasta })
        }

    VSEARCH_ASV(ch_nonchimeras_by_target)

    emit:
    // filtered  = VSEARCH_FASTQFILTER.out.fasta
    // derep     = VSEARCH_DEREPLICATE.out.fasta
    // consensus = VSEARCH_CLUSTER.out.consensus
    // nonchimeras = VSEARCH_UCHIME3_DENOVO.out.nonchimeras
    asv_fasta = VSEARCH_ASV.out.asv_fasta
    asv_table = VSEARCH_ASV.out.asv_table
}
