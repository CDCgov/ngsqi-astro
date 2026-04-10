process METAPHLAN {
    label 'process_high'
    container 'staphb/metaphlan:4.2.4'

    input:
    tuple val(meta), path(reads)
    path metaphlan_db_latest

    output:
    tuple val(meta), path("*_profile.txt"), emit: profiles
    path "versions.yml", emit: versions

        script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    // MetaPhlAn 4.2.2+ changed --input_type bowtie2out to --input_type mapout
    def input_type = "${reads}" =~ /.*\.(fastq|fq)/ ? "--input_type fastq" : "${reads}" =~ /.*\.(fasta|fna|fa)/ ? "--input_type fasta" : "${reads}".endsWith(".bowtie2out.txt") ? "--input_type mapout" : "--input_type sam"
    def input_data  = ("$input_type".contains("fastq")) && !meta.single_end ? "${reads[0]},${reads[1]}" : "${reads}"
    // MetaPhlAn 4.2.2+ changed --bowtie2out to --mapout
    def map_out = "$input_type" == "--input_type mapout" || "$input_type" == "--input_type sam" ? '' : "--mapout ${prefix}.bowtie2out.txt"

    """
    # Find the MetaPhlAn database directory and index name
    BT2_DB=\$(find -L "${metaphlan_db_latest}" -name "*rev.1.bt2l" -exec dirname {} \\; | head -1)
    BT2_DB_INDEX=\$(find -L "${metaphlan_db_latest}" -name "*.rev.1.bt2l" | head -1 | sed 's/\\.rev.1.bt2l\$//' | xargs basename)

    # Check if database was found
    if [ -z "\$BT2_DB" ] || [ -z "\$BT2_DB_INDEX" ]; then
        echo "Error: MetaPhlAn database not found in ${metaphlan_db_latest}"
        echo "Contents of database directory:"
        ls -la "${metaphlan_db_latest}"
        exit 1
    fi

    echo "Using MetaPhlAn database: \$BT2_DB"
    echo "Using MetaPhlAn index: \$BT2_DB_INDEX"

    # MetaPhlAn 4.2.2+ parameter changes:
    # --bowtie2db -> --db_dir
    # --bowtie2out -> --mapout
    # --biom -> --biom_format_output (now writes biom to stdout, need separate handling)
    metaphlan \\
        --nproc $task.cpus \\
        $input_type \\
        $input_data \\
        $args \\
        $map_out \\
        --db_dir \$BT2_DB \\
        --index \$BT2_DB_INDEX \\
        --output_file ${prefix}_profile.txt

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        metaphlan: \$(metaphlan --version 2>&1 | head -n 1 | awk '{print \$3}')
        metaphlan-database: \$(echo \$BT2_DB_INDEX)
    END_VERSIONS
    """
}

