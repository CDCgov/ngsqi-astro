process MERGE_ABUNDANCE {
    label 'process_medium'

    container 'staphb/metaphlan:4.2.4'

    input:
    path(profiles)

    output:
    path("merged_output.txt"), emit: merged_output
    
    script:
    def args = task.ext.args ?: ''
    """
    merge_metaphlan_tables.py *.txt > merged_output.txt

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        metaphlan: \$(metaphlan --version 2>&1 | awk '{print \$3}')
    END_VERSIONS
    """
}
