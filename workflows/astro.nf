nextflow.enable.dsl=2

    /*
    ================================================================================
                                Import Modules/Subworkflows
    ================================================================================
        */
include { INPUT_CHECK } from '../subworkflows/local/input_check.nf'
include { SEQTK_SAMPLE } from '../modules/nf-core/seqtk/sample/main'
include { ISOLATES_CHECK } from '../subworkflows/local/isolates_check.nf'
include { PREPROCESSING } from '../subworkflows/local/preprocessing.nf'
include { CONTIGS } from '../subworkflows/local/assembly.nf'
include { AMR } from '../subworkflows/local/arg.nf'
include { TAXONOMY } from '../subworkflows/local/taxonomy.nf'
include { MULTIQC } from '../modules/nf-core/multiqc/main'
include { CUSTOM_DUMPSOFTWAREVERSIONS } from '../modules/nf-core/custom/dumpsoftwareversions/main'
include { REFERENCE } from '../subworkflows/local/reference.nf'
include { SIMULATION } from '../subworkflows/local/simulation.nf'
include { INTEGRATE } from '../subworkflows/local/integrate.nf'
include { TAXASIM } from '../subworkflows/local/taxasim.nf'
include { CONTIGS as CONTIGSIM } from '../subworkflows/local/assembly.nf'
include { AMR as AMRSIM } from '../subworkflows/local/arg.nf'
include { paramsSummaryLog; paramsSummaryMap } from 'plugin/nf-schema'
/*
    ================================================================================
                                Print Params Summary
    ================================================================================
    */

def logo = NfcoreTemplate.logo(workflow, params.monochrome_logs)
def summary_params = paramsSummaryMap(workflow)

log.info logo + paramsSummaryLog(workflow)

WorkflowAstro.initialise(params, log)

/*
    ================================================================================
                                Validate Inputs
    ================================================================================
    */

// Check input path parameters to see if they exist
def checkPathParamList = [ params.input, params.multiqc_config ]
// Only check isolates file if simulation is enabled
if (!params.skip_simulation) {
    checkPathParamList.add(params.isolates)
}
for (param in checkPathParamList) { if (param) { file(param, checkIfExists: true) } }

// Check mandatory parameters
if (params.input) { ch_input = file(params.input) } else { exit 1, 'Input samplesheet not specified!' }
// Make isolates optional when skip_simulation is true
if (!params.skip_simulation) {
    if (params.isolates) { isolates = file(params.isolates) } else { exit 1, 'Isolate samplesheet not specified!' }
}
if (params.ncbi_api_key) { ncbi_api_key = params.ncbi_api_key } else { exit 1, 'NCBI API key not specified!' }
if (params.ncbi_email) { ncbi_email = params.ncbi_email } else { exit 1, 'NCBI email not specified!' }
if (params.taxadb) { ch_metaphlan_db = params.taxadb } else { exit 1, 'MetaPhlAn Database not specified!' }

/*
    ================================================================================
                                Config Files
    ================================================================================
    */

ch_multiqc_config          = Channel.fromPath("$projectDir/assets/multiqc_config.yml", checkIfExists: true)
ch_multiqc_logo            = params.multiqc_logo   ? Channel.fromPath( params.multiqc_logo, checkIfExists: true ) : Channel.empty()
ch_multiqc_custom_methods_description = params.multiqc_methods_description ? file(params.multiqc_methods_description, checkIfExists: true) : file("$projectDir/assets/methods_description_template.yml", checkIfExists: true)

/*
    ================================================================================
                                Run Main Workflow
    ================================================================================
    */

def multiqc_report = []

workflow ASTRO {
    
    ch_versions = Channel.empty()

    /*
    ================================================================================
                                Samplesheet Validation
    ================================================================================
    */
    
    INPUT_CHECK(ch_input)
    ch_versions = ch_versions.mix(INPUT_CHECK.out.versions)

    /*
    ================================================================================
                                Subsampling (Optional)
    ================================================================================
    */
    if (params.subsample_reads) {
        // Add sample_size to the reads channel: (meta, reads) -> (meta, reads, sample_size)
        ch_reads_with_size = INPUT_CHECK.out.reads
            .map { meta, reads -> [ meta, reads, params.subsample_depth ] }
        
        SEQTK_SAMPLE(ch_reads_with_size)
        ch_reads = SEQTK_SAMPLE.out.reads
        ch_versions = ch_versions.mix(SEQTK_SAMPLE.out.versions)
    } else {
        ch_reads = INPUT_CHECK.out.reads
    }

    // Only check isolates if simulation is enabled
    if (!params.skip_simulation) {
        ISOLATES_CHECK(isolates)
        ch_versions = ch_versions.mix(ISOLATES_CHECK.out.versions)
    }

    /*
    ================================================================================
                                Preprocessing & QC
    ================================================================================
    */

    PREPROCESSING(ch_reads, params.ref)
    ch_versions = ch_versions.mix(PREPROCESSING.out.versions)

/*
    ================================================================================
                                ASSEMBLY & QC
    ================================================================================
    */
    
    CONTIGS(PREPROCESSING.out.reads)
    ch_versions = ch_versions.mix(CONTIGS.out.versions)
    
    /*
    ================================================================================
                                ARG Detection
    ================================================================================
    */

    AMR(CONTIGS.out.contigs, params.megares, params.resfinder, params.plasmidfinder, params.card, params.amrfinderdb)
    ch_versions = ch_versions.mix(AMR.out.versions)

    /*
    ================================================================================
                                Taxonomic Classification
    ================================================================================
    */
    TAXONOMY(PREPROCESSING.out.reads, params.hclust2, ch_metaphlan_db)
    ch_versions = ch_versions.mix(TAXONOMY.out.versions)
    
    /*
    ================================================================================
                                Simulation & QC (Conditional)
    ================================================================================
    */
    if (!params.skip_simulation) {
        REFERENCE(ISOLATES_CHECK.out.ch_isolates, params.downloadref_script, params.downloadgenome_script, params.ncbi_email, params.ncbi_api_key)
        SIMULATION(REFERENCE.out.paired_data, PREPROCESSING.out.ch_readlength)
        ch_versions = ch_versions.mix(SIMULATION.out.versions)
        
        INTEGRATE(SIMULATION.out.ch_simreads, PREPROCESSING.out.reads)
        sim_reads = INTEGRATE.out.integrated_reads
        ch_versions = ch_versions.mix(INTEGRATE.out.versions)

        /*
        ================================================================================
                                    Simulation - Taxonomic Classification
        ================================================================================
        */
        if (params.postsim) {
            TAXASIM(sim_reads, ch_metaphlan_db, params.hclust2)
            ch_versions = ch_versions.mix(TAXASIM.out.versions)
            
            /*
            ================================================================================
                                    Simulation - Assembly & QC
            ================================================================================
            */
            CONTIGSIM(sim_reads)
            ch_versions = ch_versions.mix(CONTIGSIM.out.versions)

            /*
            ================================================================================
                                    Simulation - ARG Detection
            ================================================================================
            */
            AMRSIM(CONTIGSIM.out.contigs, params.megares, params.resfinder, params.plasmidfinder, params.card, params.amrfinderdb)
            ch_versions = ch_versions.mix(AMRSIM.out.versions)
        }
    }
    
    /*
    ================================================================================
                                Versions Reports
    ================================================================================
    */
    ch_versions_unique = ch_versions.unique()
    CUSTOM_DUMPSOFTWAREVERSIONS(ch_versions_unique.collectFile(name: 'collated_versions.yml'))

    /*
    ================================================================================
                                MultiQC
    ================================================================================
    */

    workflow_summary    = WorkflowAstro.paramsSummaryMultiqc(workflow, summary_params)
    ch_workflow_summary = Channel.value(workflow_summary)

    ch_multiqc_files = Channel.empty()
    ch_multiqc_files = ch_multiqc_files.mix(ch_workflow_summary.collectFile(name: 'workflow_summary_mqc.yaml'))
    ch_multiqc_files = ch_multiqc_files.mix(CUSTOM_DUMPSOFTWAREVERSIONS.out.mqc_yml.collect())
    ch_multiqc_files = ch_multiqc_files.mix(PREPROCESSING.out.multiqc.collect{it[1]}.ifEmpty([]))
    ch_multiqc_files = ch_multiqc_files.mix(CONTIGS.out.multiqc.collect{it[1]}.ifEmpty([]))

    if (!params.skip_simulation) {
        ch_multiqc_files = ch_multiqc_files.mix(INTEGRATE.out.multiqc.collect{it[1]}.ifEmpty([]))
    }

    MULTIQC (
        ch_multiqc_files.collect(), ch_multiqc_config
    )

    multiqc_report = MULTIQC.out.report.toList()
    ch_versions    = ch_versions.mix(MULTIQC.out.versions)

}
