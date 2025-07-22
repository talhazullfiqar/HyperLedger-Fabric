#!/usr/bin/env bash

source scripts/utils.sh

CHANNEL_NAME=${1:-"mychannel"}
CC_NAME=${2}
CC_SRC_PATH=${3}
CC_SRC_LANGUAGE=${4}
CC_VERSION=${5:-"1.0"}
CC_SEQUENCE=${6:-"1"}
CC_INIT_FCN=${7:-"NA"}
CC_END_POLICY=${8:-"NA"}
CC_COLL_CONFIG=${9:-"NA"}
DELAY=${10:-"3"}
MAX_RETRY=${11:-"5"}
VERBOSE=${12:-"false"}

println "executing with the following"
println "- CHANNEL_NAME: ${C_GREEN}${CHANNEL_NAME}${C_RESET}"
println "- CC_NAME: ${C_GREEN}${CC_NAME}${C_RESET}"
println "- CC_SRC_PATH: ${C_GREEN}${CC_SRC_PATH}${C_RESET}"
println "- CC_SRC_LANGUAGE: ${C_GREEN}${CC_SRC_LANGUAGE}${C_RESET}"
println "- CC_VERSION: ${C_GREEN}${CC_VERSION}${C_RESET}"
println "- CC_SEQUENCE: ${C_GREEN}${CC_SEQUENCE}${C_RESET}"
println "- CC_END_POLICY: ${C_GREEN}${CC_END_POLICY}${C_RESET}"
println "- CC_COLL_CONFIG: ${C_GREEN}${CC_COLL_CONFIG}${C_RESET}"
println "- CC_INIT_FCN: ${C_GREEN}${CC_INIT_FCN}${C_RESET}"
println "- DELAY: ${C_GREEN}${DELAY}${C_RESET}"
println "- MAX_RETRY: ${C_GREEN}${MAX_RETRY}${C_RESET}"
println "- VERBOSE: ${C_GREEN}${VERBOSE}${C_RESET}"

INIT_REQUIRED="--init-required"
# check if the init fcn should be called
if [ "$CC_INIT_FCN" = "NA" ]; then
  INIT_REQUIRED=""
fi

if [ "$CC_END_POLICY" = "NA" ]; then
  CC_END_POLICY=""
else
  CC_END_POLICY="--signature-policy $CC_END_POLICY"
fi

if [ "$CC_COLL_CONFIG" = "NA" ]; then
  CC_COLL_CONFIG=""
else
  CC_COLL_CONFIG="--collections-config $CC_COLL_CONFIG"
fi

FABRIC_CFG_PATH=$PWD/../config/

# import utils
. scripts/envVar.sh
. scripts/ccutils.sh

function checkPrereqs() {
  jq --version > /dev/null 2>&1

  if [[ $? -ne 0 ]]; then
    errorln "jq command not found..."
    errorln
    errorln "Follow the instructions in the Fabric docs to install the prereqs"
    errorln "https://hyperledger-fabric.readthedocs.io/en/latest/prereqs.html"
    exit 1
  fi
}

# check for prerequisites
checkPrereqs

## package the chaincode
infoln "Packaging chaincode..."
./scripts/packageCC.sh $CC_NAME $CC_SRC_PATH $CC_SRC_LANGUAGE $CC_VERSION 
if [ $? -ne 0 ]; then
  errorln "Failed to package chaincode"
  exit 1
fi

PACKAGE_ID=$(peer lifecycle chaincode calculatepackageid ${CC_NAME}.tar.gz)
infoln "Chaincode package ID: $PACKAGE_ID"

## Install chaincode based on channel name
infoln "Installing chaincode on peer0.org1..."
installChaincode 1
if [ $? -ne 0 ]; then
  errorln "Failed to install chaincode on peer0.org1"
  exit 1
fi
infoln "Installing chaincode on peer0.org2..."
installChaincode 2
if [ $? -ne 0 ]; then
  errorln "Failed to install chaincode on peer0.org2"
  exit 1
fi
if [ "$CHANNEL_NAME" != "channelorg12" ]; then
  infoln "Installing chaincode on peer0.org3..."
  installChaincode 3
  if [ $? -ne 0 ]; then
    errorln "Failed to install chaincode on peer0.org3"
    exit 1
  fi
fi

resolveSequence

## query whether the chaincode is installed
infoln "Querying installed chaincode on peer0.org1..."
queryInstalled 1
if [ $? -ne 0 ]; then
  errorln "Failed to query installed chaincode on peer0.org1"
  exit 1
fi
infoln "Querying installed chaincode on peer0.org2..."
queryInstalled 2
if [ $? -ne 0 ]; then
  errorln "Failed to query installed chaincode on peer0.org2"
  exit 1
fi
if [ "$CHANNEL_NAME" != "channelorg12" ]; then
  infoln "Querying installed chaincode on peer0.org3..."
  queryInstalled 3
  if [ $? -ne 0 ]; then
    errorln "Failed to query installed chaincode on peer0.org3"
    exit 1
  fi
fi

## approve the definition for org1
infoln "Approving chaincode definition for Org1..."
approveForMyOrg 1
if [ $? -ne 0 ]; then
  errorln "Failed to approve chaincode definition for Org1"
  exit 1
fi

## check whether the chaincode definition is ready to be committed
infoln "Checking commit readiness on peer0.org1..."
checkCommitReadiness 1 "\"Org1MSP\": true" "\"Org2MSP\": false"
if [ $? -ne 0 ]; then
  errorln "Failed to check commit readiness on peer0.org1"
  exit 1
fi
infoln "Checking commit readiness on peer0.org2..."
checkCommitReadiness 2 "\"Org1MSP\": true" "\"Org2MSP\": false"
if [ $? -ne 0 ]; then
  errorln "Failed to check commit readiness on peer0.org2"
  exit 1
fi
if [ "$CHANNEL_NAME" != "channelorg12" ]; then
  infoln "Checking commit readiness on peer0.org3..."
  checkCommitReadiness 3 "\"Org1MSP\": true" "\"Org2MSP\": false" "\"Org3MSP\": false"
  if [ $? -ne 0 ]; then
    errorln "Failed to check commit readiness on peer0.org3"
    exit 1
  fi
fi

## now approve for org2
infoln "Approving chaincode definition for Org2..."
approveForMyOrg 2
if [ $? -ne 0 ]; then
  errorln "Failed to approve chaincode definition for Org2"
  exit 1
fi

## check whether the chaincode definition is ready to be committed
infoln "Checking commit readiness on peer0.org1 after Org2 approval..."
checkCommitReadiness 1 "\"Org1MSP\": true" "\"Org2MSP\": true"
if [ $? -ne 0 ]; then
  errorln "Failed to check commit readiness on peer0.org1 after Org2 approval"
  exit 1
fi
infoln "Checking commit readiness on peer0.org2 after Org2 approval..."
checkCommitReadiness 2 "\"Org1MSP\": true" "\"Org2MSP\": true"
if [ $? -ne 0 ]; then
  errorln "Failed to check commit readiness on peer0.org2 after Org2 approval"
  exit 1
fi
if [ "$CHANNEL_NAME" != "channelorg12" ]; then
  infoln "Checking commit readiness on peer0.org3 after Org2 approval..."
  checkCommitReadiness 3 "\"Org1MSP\": true" "\"Org2MSP\": true" "\"Org3MSP\": false"
  if [ $? -ne 0 ]; then
    errorln "Failed to check commit readiness on peer0.org3 after Org2 approval"
    exit 1
  fi
fi

## approve for org3 only if channel is not channelorg12
if [ "$CHANNEL_NAME" != "channelorg12" ]; then
  infoln "Approving chaincode definition for Org3..."
  approveForMyOrg 3
  if [ $? -ne 0 ]; then
    errorln "Failed to approve chaincode definition for Org3"
    exit 1
  fi
  infoln "Checking commit readiness on peer0.org1 after Org3 approval..."
  checkCommitReadiness 1 "\"Org1MSP\": true" "\"Org2MSP\": true" "\"Org3MSP\": true"
  if [ $? -ne 0 ]; then
    errorln "Failed to check commit readiness on peer0.org1 after Org3 approval"
    exit 1
  fi
  infoln "Checking commit readiness on peer0.org2 after Org3 approval..."
  checkCommitReadiness 2 "\"Org1MSP\": true" "\"Org2MSP\": true" "\"Org3MSP\": true"
  if [ $? -ne 0 ]; then
    errorln "Failed to check commit readiness on peer0.org2 after Org3 approval"
    exit 1
  fi
  infoln "Checking commit readiness on peer0.org3 after Org3 approval..."
  checkCommitReadiness 3 "\"Org1MSP\": true" "\"Org2MSP\": true" "\"Org3MSP\": true"
  if [ $? -ne 0 ]; then
    errorln "Failed to check commit readiness on peer0.org3 after Org3 approval"
    exit 1
  fi
fi

## commit the chaincode definition
if [ "$CHANNEL_NAME" = "channelorg12" ]; then
  infoln "Committing chaincode definition for Org1 and Org2 on channel 'channelorg12'..."
  commitChaincodeDefinition 1 2
  if [ $? -ne 0 ]; then
    errorln "Failed to commit chaincode definition for Org1 and Org2"
    exit 1
  fi
else
  infoln "Committing chaincode definition for Org1, Org2, and Org3 on channel '$CHANNEL_NAME'..."
  commitChaincodeDefinition 1 2 3
  if [ $? -ne 0 ]; then
    errorln "Failed to commit chaincode definition for Org1, Org2, and Org3"
    exit 1
  fi
fi

## query committed definition
infoln "Querying committed chaincode definition on peer0.org1..."
queryCommitted 1
if [ $? -ne 0 ]; then
  errorln "Failed to query committed chaincode definition on peer0.org1"
  exit 1
fi
infoln "Querying committed chaincode definition on peer0.org2..."
queryCommitted 2
if [ $? -ne 0 ]; then
  errorln "Failed to query committed chaincode definition on peer0.org2"
  exit 1
fi
if [ "$CHANNEL_NAME" != "channelorg12" ]; then
  infoln "Querying committed chaincode definition on peer0.org3..."
  queryCommitted 3
  if [ $? -ne 0 ]; then
    errorln "Failed to query committed chaincode definition on peer0.org3"
    exit 1
  fi
fi

## Invoke the chaincode
if [ "$CC_INIT_FCN" = "NA" ]; then
  infoln "Chaincode initialization is not required"
else
  if [ "$CHANNEL_NAME" = "channelorg12" ]; then
    infoln "Invoking chaincode initialization for Org1 and Org2..."
    chaincodeInvokeInit 1 2
    if [ $? -ne 0 ]; then
      errorln "Failed to invoke chaincode initialization for Org1 and Org2"
      exit 1
    fi
  else
    infoln "Invoking chaincode initialization for Org1, Org2, and Org3..."
    chaincodeInvokeInit 1 2 3
    if [ $? -ne 0 ]; then
      errorln "Failed to invoke chaincode initialization for Org1, Org2, and Org3"
      exit 1
    fi
  fi
fi

exit 0