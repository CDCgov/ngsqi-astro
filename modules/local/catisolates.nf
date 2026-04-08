process CATISOLATES {
    label 'process_medium'
    
    container "${ workflow.containerEngine == 'singularity' ?
        'https://depot.galaxyproject.org/singularity/pigz:2.8' :
        'biocontainers/pigz:2.8' }"
    
    input:
    path(copynumber_read1)
    path(copynumber_read2)

    output:
    path "combined_isolates_read1.fq.gz", emit: isolates_read1
    path "combined_isolates_read2.fq.gz", emit: isolates_read2

    script:
    """
    zcat ${copynumber_read1} | pigz -p ${task.cpus} > combined_isolates_read1.fq.gz
    zcat ${copynumber_read2} | pigz -p ${task.cpus} > combined_isolates_read2.fq.gz
    """
}
