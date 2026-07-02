githubConfigUrl: "${github_config_url}"
%{~ if runner_group != "" }
runnerGroup: "${runner_group}"
%{~ endif }
runnerScaleSetName: "${runner_scale_set_name}"

minRunners: ${min_runners}
maxRunners: ${max_runners}

containerMode:
  type: ${container_mode}

template:
  spec:
    initContainers:
      - name: init-dind-rootless
        imagePullPolicy: IfNotPresent
    containers:
      - name: runner
        image: "${runner_image}"
        imagePullPolicy: IfNotPresent
        command:
          - /home/runner/run.sh
