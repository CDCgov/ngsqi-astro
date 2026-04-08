process CATMETAGENOMICS {
    label 'process_medium'
    
    container "${ workflow.containerEngine == 'singularity' ?
        'https://depot.galaxyproject.org/singularity/pigz:2.8' :
        'biocontainers/pigz:2.8' }"
    
    input:
    path(combined_isolates_read1)
    path(combined_isolates_read2)
    tuple val(meta), path(reads)
    
    output:
    tuple val(meta), path("*_integrated.fastq.gz"), emit: integrated_reads
    
    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    
    """
    zcat ${combined_isolates_read1} ${reads[0]} | pigz -p ${task.cpus} > "${prefix}_1_integrated.fastq.gz"
    zcat ${combined_isolates_read2} ${reads[1]} | pigz -p ${task.cpus} > "${prefix}_2_integrated.fastq.gz"
    """
}