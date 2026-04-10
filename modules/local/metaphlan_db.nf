process METAPHLAN_DB {

    container 'staphb/metaphlan:4.2.4'

    output:
    path "metaphlan_db_latest"      , emit: db
    path "versions.yml"             , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def database_version = 'mpa_vJan25_CHOCOPhlAnSGB_202503'

    """
    mkdir -p metaphlan_db_latest

    # MetaPhlAn 4.2.2+ changed --bowtie2db to --db_dir
    metaphlan \\
        --install \\
        --index $database_version \\
        --nproc $task.cpus \\
        --db_dir metaphlan_db_latest \\
        $args

    # Verify database was created properly
    echo "MetaPhlAn database creation completed. Contents:"
    find metaphlan_db_latest -type f -name "*.bt2*" | head -10

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        metaphlan: \$(metaphlan --version 2>&1 | head -n 1 | awk '{print \$3}')
        metaphlan-database: $database_version
    END_VERSIONS
    """
}
